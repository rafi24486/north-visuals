import Foundation
import AppKit

extension AppState {
    var projectDir: URL { Engine.workspace.appendingPathComponent("Projects/\(projectID.uuidString)", isDirectory: true) }

    var selectedLayerIndex: Int? {
        guard let id = selectedLayerID else { return nil }
        return doc?.layers.firstIndex { $0.id == id }
    }

    /// Prompt → Gemini scene file → composition → draft render.
    func generate() async {
        guard !isBusy else { return }
        guard let key = Keychain.load() else { lastError = "Add your Gemini API key in Settings first."; return }
        let brief = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !brief.isEmpty else { lastError = "Describe your motion graphics in the prompt box first."; return }

        isBusy = true
        lastError = nil
        steps = [.plan: .running(nil), .build: .waiting, .animate: .waiting, .export: .waiting]
        defer { isBusy = false }

        let started = Date()
        var voSeconds: Double?
        if let vo = voiceoverURL { voSeconds = await Engine.duration(of: vo) }
        let request = GenerationRequest(prompt: brief, script: readScript(), voiceoverSeconds: voSeconds,
                                        style: selectedStyle, aspect: aspect, assets: assetDescriptions())
        do {
            usage.record()
            var newDoc = try await GeminiClient.generateScenes(key: key, request: request)
            if let voSeconds { newDoc.duration = voSeconds }
            doc = newDoc
            selectedLayerID = nil
            steps[.plan] = .done(elapsed(since: started))
        } catch {
            steps[.plan] = .failed
            lastError = error.localizedDescription
            return
        }
        await renderPreview()
    }

    /// Re-renders the current scene file after timeline edits (no Gemini request).
    func renderPreview() async {
        guard let doc else { return }
        isBusy = true
        defer { isBusy = false }
        lastError = nil
        let buildStart = Date()
        steps[.build] = .running(nil)
        steps[.animate] = .waiting
        let (w, h) = aspect.size
        do {
            try? FileManager.default.removeItem(at: projectDir)
            var assetMap: [String: URL] = [:]
            for a in assets { assetMap[a.handle] = a.url }
            try Composer.buildProject(.init(doc: doc, width: w, height: h, assets: assetMap,
                                            voiceover: voiceoverURL, gsapFile: Engine.gsapURL), in: projectDir)
            steps[.build] = .done(elapsed(since: buildStart))
        } catch {
            steps[.build] = .failed
            lastError = "Couldn't build the composition: \(error.localizedDescription)"
            return
        }

        let renderStart = Date()
        steps[.animate] = .running(nil)
        do {
            try await Engine.ensureBrowser()
            let out = projectDir.appendingPathComponent("preview-\(Int(Date().timeIntervalSince1970)).mp4")
            try await Engine.render(project: projectDir, output: out, quality: "draft") { fraction in
                Task { @MainActor in self.steps[.animate] = .running(fraction) }
            }
            previewURL = out
            needsUpdate = false
            steps[.animate] = .done(elapsed(since: renderStart))
        } catch {
            steps[.animate] = .failed
            lastError = error.localizedDescription
        }
    }

    /// Final high-quality render, converted to the chosen preset, saved to the output folder.
    func exportVideo() async {
        guard doc != nil, !isBusy else { return }
        if needsUpdate || previewURL == nil { await renderPreview() }
        guard lastError == nil else { return }
        isBusy = true
        defer { isBusy = false }
        let start = Date()
        steps[.export] = .running(nil)
        let preset = ExportPreset.all.first { $0.id == exportPresetID } ?? ExportPreset.all[0]
        do {
            try FileManager.default.createDirectory(at: outputFolder, withIntermediateDirectories: true)
            let master = projectDir.appendingPathComponent("master.mp4")
            try await Engine.render(project: projectDir, output: master, quality: "high") { fraction in
                Task { @MainActor in self.steps[.export] = .running(fraction * 0.9) }
            }
            let name = Composer.safeName(doc?.title ?? "north-visuals")
            let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
            let out = outputFolder.appendingPathComponent("\(name) \(stamp).\(preset.fileExtension)")
            try await Engine.export(master, to: out, preset: preset)
            let (w, h) = aspect.size
            exports.insert(ExportItem(url: out, preset: preset.name, resolution: "\(w) × \(h)", date: Date()), at: 0)
            steps[.export] = .done(elapsed(since: start))
            exportMessage = "Saved \(out.lastPathComponent)"
        } catch {
            steps[.export] = .failed
            lastError = error.localizedDescription
        }
    }

    func updateLayer(_ layer: Layer) {
        guard var d = doc, let i = d.layers.firstIndex(where: { $0.id == layer.id }) else { return }
        d.layers[i] = layer
        doc = d
        needsUpdate = true
    }

    func deleteSelectedLayer() {
        guard var d = doc, let i = selectedLayerIndex else { return }
        d.layers.remove(at: i)
        doc = d
        selectedLayerID = nil
        needsUpdate = true
    }

    private func readScript() -> String? {
        guard let url = scriptURL else { return nil }
        if url.pathExtension.lowercased() == "rtf",
           let attributed = try? NSAttributedString(url: url, options: [:], documentAttributes: nil) {
            return attributed.string
        }
        return try? String(contentsOf: url, encoding: .utf8)
    }

    private func assetDescriptions() -> [(handle: String, kind: String, detail: String)] {
        assets.map { asset in
            var detail = asset.url.lastPathComponent
            if asset.kind == .image, let image = NSImage(contentsOf: asset.url), image.size.height > 0 {
                detail += String(format: ", aspect %.2f", image.size.width / image.size.height)
            }
            return (asset.handle, asset.kind.rawValue, detail)
        }
    }

    private func elapsed(since date: Date) -> String {
        let s = Int(Date().timeIntervalSince(date))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}

/// Headless mode used by the CI smoke test: `NorthVisuals --render-sample out.mp4`.
enum SmokeTest {
    static func runIfRequested() {
        let args = CommandLine.arguments
        guard let i = args.firstIndex(of: "--render-sample"), i + 1 < args.count else { return }
        let output = URL(fileURLWithPath: args[i + 1])
        let semaphore = DispatchSemaphore(value: 0)
        Task.detached {
            do {
                let dir = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent("nv-sample")
                try? FileManager.default.removeItem(at: dir)
                try Composer.buildProject(.init(doc: Composer.sample, width: 1080, height: 1920, assets: [:],
                                                voiceover: nil, gsapFile: Engine.gsapURL), in: dir)
                print("Composition written to \(dir.path)")
                try await Engine.ensureBrowser { print($0) }
                try await Engine.render(project: dir, output: output, quality: "draft") { print(String(format: "progress %.0f%%", $0 * 100)) }
                print("Rendered \(output.path)")
                exit(0)
            } catch {
                print("SMOKE TEST FAILED: \(error.localizedDescription)")
                exit(1)
            }
        }
        semaphore.wait()
    }
}
