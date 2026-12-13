import Foundation

/// Runs the bundled Node + Hyperframes renderer and FFmpeg.
enum Engine {
    enum EngineError: LocalizedError {
        case missing(String)
        case failed(String)
        var errorDescription: String? {
            switch self {
            case .missing(let what): return "\(what) is missing from the app. Please download the latest build."
            case .failed(let message): return message
            }
        }
    }

    static var resources: URL { Bundle.main.resourceURL ?? URL(fileURLWithPath: ".") }
    static var nodeURL: URL { resources.appendingPathComponent("node/node") }
    static var engineDir: URL { resources.appendingPathComponent("engine") }
    static var gsapURL: URL { engineDir.appendingPathComponent("node_modules/gsap/dist/gsap.min.js") }

    /// The Hyperframes CLI script (resolved from node_modules/.bin).
    static var hyperframesCLI: URL? {
        let link = engineDir.appendingPathComponent("node_modules/.bin/hyperframes")
        let resolved = link.resolvingSymlinksInPath()
        return FileManager.default.fileExists(atPath: resolved.path) ? resolved : nil
    }

    static var isInstalled: Bool {
        FileManager.default.isExecutableFile(atPath: nodeURL.path) && hyperframesCLI != nil
            && FileManager.default.fileExists(atPath: gsapURL.path)
    }

    /// Where projects and renders live.
    static var workspace: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        return base.appendingPathComponent("North Visuals", isDirectory: true)
    }

    static var environment: [String: String] {
        var env = ProcessInfo.processInfo.environment
        let bin = resources.appendingPathComponent("bin").path
        let node = resources.appendingPathComponent("node").path
        env["PATH"] = [bin, node, "/usr/bin", "/bin", "/usr/sbin", "/sbin"].joined(separator: ":")
        env["NO_COLOR"] = "1"
        env["CI"] = "1"            // non-interactive output
        env["HYPERFRAMES_NO_UPDATE_CHECK"] = "1"
        return env
    }

    /// Runs a command, streaming each output line to `onLine`.
    static func stream(_ executable: URL, _ args: [String], cwd: URL? = nil,
                       onLine: @escaping @Sendable (String) -> Void = { _ in }) async -> (Int32, String) {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = executable
            process.arguments = args
            process.environment = environment
            if let cwd { process.currentDirectoryURL = cwd }
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            let buffer = LineBuffer()
            pipe.fileHandleForReading.readabilityHandler = { handle in
                let data = handle.availableData
                guard !data.isEmpty else { return }
                for line in buffer.append(data) { onLine(line) }
            }
            process.terminationHandler = { p in
                pipe.fileHandleForReading.readabilityHandler = nil
                let rest = pipe.fileHandleForReading.readDataToEndOfFile()
                for line in buffer.append(rest) { onLine(line) }
                continuation.resume(returning: (p.terminationStatus, buffer.tail))
            }
            do {
                try process.run()
            } catch {
                pipe.fileHandleForReading.readabilityHandler = nil
                continuation.resume(returning: (-1, error.localizedDescription))
            }
        }
    }

    /// Makes sure Hyperframes has a Chrome to render with (downloads it once, ~150 MB).
    static func ensureBrowser(onLine: @escaping @Sendable (String) -> Void = { _ in }) async throws {
        guard let cli = hyperframesCLI else { throw EngineError.missing("The Hyperframes renderer") }
        let (status, tail) = await stream(nodeURL, [cli.path, "browser", "ensure"], onLine: onLine)
        if status != 0 { throw EngineError.failed("Couldn't set up the rendering browser:\n\(tail)") }
    }

    /// Renders a Hyperframes project folder to MP4. `progress` gets 0…1.
    static func render(project: URL, output: URL, quality: String, fps: Int = 30,
                       progress: @escaping @Sendable (Double) -> Void) async throws {
        guard isInstalled, let cli = hyperframesCLI else { throw EngineError.missing("The Hyperframes renderer") }
        try? FileManager.default.removeItem(at: output)
        let regex = try? NSRegularExpression(pattern: #"(\d+)\s*/\s*(\d+)"#)
        let (status, tail) = await stream(nodeURL, [cli.path, "render", project.path, "--output", output.path,
                                                    "--quality", quality, "--fps", String(fps)],
                                          cwd: project) { line in
            guard let regex,
                  let m = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
                  let a = Range(m.range(at: 1), in: line), let b = Range(m.range(at: 2), in: line),
                  let done = Double(line[a]), let total = Double(line[b]), total > 0 else { return }
            progress(min(1, done / total))
        }
        guard status == 0, FileManager.default.fileExists(atPath: output.path) else {
            throw EngineError.failed("Rendering failed (code \(status)):\n\(tail)")
        }
    }

    /// Duration of an audio or video file in seconds, using the bundled ffprobe.
    static func duration(of url: URL) async -> Double? {
        guard let ffprobe = BundledTools.url("ffprobe") else { return nil }
        let r = await BundledTools.run(ffprobe, ["-v", "error", "-show_entries", "format=duration", "-of", "csv=p=0", url.path])
        return Double(r.output.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    /// Converts a rendered MP4 to the chosen export preset.
    static func export(_ source: URL, to output: URL, preset: ExportPreset) async throws {
        try? FileManager.default.removeItem(at: output)
        if preset.id == "h264" {
            try FileManager.default.copyItem(at: source, to: output)
            return
        }
        guard let ffmpeg = BundledTools.url("ffmpeg") else { throw EngineError.missing("FFmpeg") }
        let args = ["-y", "-hide_banner", "-i", source.path] + preset.ffmpegVideoArgs + ["-c:a", "aac", "-b:a", "256k", output.path]
        let r = await BundledTools.run(ffmpeg, args)
        if r.status != 0 {
            throw EngineError.failed("Export failed:\n" + r.output.split(separator: "\n").suffix(4).joined(separator: "\n"))
        }
    }
}

/// Splits streamed output into lines (thread-safe) and keeps the last few for error messages.
final class LineBuffer: @unchecked Sendable {
    private var partial = ""
    private var lines: [String] = []
    private let lock = NSLock()

    func append(_ data: Data) -> [String] {
        lock.lock(); defer { lock.unlock() }
        partial += String(decoding: data, as: UTF8.self).replacingOccurrences(of: "\r", with: "\n")
        var parts = partial.components(separatedBy: "\n")
        partial = parts.removeLast()
        let complete = parts.filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        lines.append(contentsOf: complete)
        if lines.count > 40 { lines.removeFirst(lines.count - 40) }
        return complete
    }

    var tail: String {
        lock.lock(); defer { lock.unlock() }
        return (lines.suffix(12) + (partial.isEmpty ? [] : [partial])).joined(separator: "\n")
    }
}
