import SwiftUI
import AppKit

// MARK: - Exports

struct ExportsView: View {
    @EnvironmentObject var state: AppState
    @State private var rendering = false
    @State private var progressNote = ""
    @State private var errorText: String?

    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            VStack(alignment: .leading, spacing: 20) {
                ScreenHeader(title: "Exports",
                             subtitle: "Renders run one at a time to keep your Mac fast. Finished videos land in your output folder.")

                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 16) {
                        Image(systemName: rendering ? "gearshape.2" : "checkmark.seal")
                            .font(.system(size: 22)).foregroundStyle(NV.pink)
                            .frame(width: 64, height: 46)
                            .background(RoundedRectangle(cornerRadius: 10).fill(NV.orchid.opacity(0.25)))
                        VStack(alignment: .leading, spacing: 4) {
                            Text(rendering ? "Rendering test video…" : "Engine check").font(.system(size: 16, weight: .semibold))
                            Text(progressNote.isEmpty
                                 ? "Render a 5-second test clip with the built-in FFmpeg to confirm everything works."
                                 : progressNote)
                                .font(.system(size: 13)).foregroundStyle(NV.muted)
                        }
                        Spacer()
                        Button(rendering ? "Rendering…" : "Render test video") { Task { await renderTest() } }
                            .buttonStyle(PrimaryButtonStyle())
                            .disabled(rendering)
                    }
                    if rendering { ProgressView().progressViewStyle(.linear).tint(NV.lilac) }
                    if let errorText {
                        Text(errorText).font(.system(size: 12.5)).foregroundStyle(Color(hex: 0xFCA5A5)).textSelection(.enabled)
                    }
                }
                .padding(20)
                .background(RoundedRectangle(cornerRadius: 18).fill(Color(hex: 0x3C1E42, alpha: 0.6)))
                .overlay(RoundedRectangle(cornerRadius: 18).stroke(NV.lilac.opacity(0.35)))

                HStack {
                    Text("Finished").font(.system(size: 18, weight: .semibold))
                    Spacer()
                    Text("\(state.exports.count) videos").font(.system(size: 13.5)).foregroundStyle(NV.muted)
                }

                if state.exports.isEmpty {
                    Text("Finished videos appear here.")
                        .font(.system(size: 14)).foregroundStyle(NV.muted)
                        .frame(maxWidth: .infinity, minHeight: 120)
                        .nvCard()
                } else {
                    VStack(spacing: 0) {
                        HStack {
                            Text("VIDEO").frame(maxWidth: .infinity, alignment: .leading)
                            Text("FORMAT").frame(width: 130, alignment: .leading)
                            Text("RESOLUTION").frame(width: 120, alignment: .leading)
                            Text("SIZE").frame(width: 80, alignment: .trailing)
                            Text("").frame(width: 80)
                        }
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(NV.faint)
                        .padding(.horizontal, 14).frame(height: 40)
                        Divider().overlay(Color.white.opacity(0.1))
                        ForEach(state.exports) { item in
                            HStack {
                                Text(item.url.lastPathComponent).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                                Text(item.preset).frame(width: 130, alignment: .leading)
                                Text(item.resolution).frame(width: 120, alignment: .leading)
                                Text(item.sizeText).frame(width: 80, alignment: .trailing)
                                HStack(spacing: 6) {
                                    Button { NSWorkspace.shared.activateFileViewerSelecting([item.url]) } label: { Image(systemName: "folder") }
                                        .help("Show in Finder")
                                    Button { NSWorkspace.shared.open(item.url) } label: { Image(systemName: "play") }
                                        .help("Play")
                                }
                                .buttonStyle(.plain)
                                .frame(width: 80, alignment: .trailing)
                            }
                            .font(.system(size: 14))
                            .padding(.horizontal, 14).frame(height: 50)
                            Divider().overlay(Color.white.opacity(0.06))
                        }
                    }
                    .nvCard(padding: 0)
                }
                Spacer()
            }
            .frame(maxWidth: .infinity, alignment: .top)

            VStack(alignment: .leading, spacing: 12) {
                Text("Export presets").font(.system(size: 19, weight: .semibold))
                ForEach(ExportPreset.all) { preset in
                    let on = preset.id == state.exportPresetID
                    Button { state.exportPresetID = preset.id } label: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(preset.name).font(.system(size: 15, weight: .semibold))
                            Text(preset.detail).font(.system(size: 12.5)).foregroundStyle(NV.muted)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 13).fill(on ? NV.lilac.opacity(0.12) : Color.white.opacity(0.04)))
                        .overlay(RoundedRectangle(cornerRadius: 13).stroke(on ? NV.lilac : NV.stroke, lineWidth: on ? 2 : 1))
                    }
                    .buttonStyle(.plain)
                }
                Text("Save to").font(.system(size: 14)).foregroundStyle(NV.muted).padding(.top, 6)
                Button {
                    if let url = FilePicker.pickFolder(message: "Choose where finished videos are saved") { state.outputFolder = url }
                } label: {
                    Label(state.outputFolder.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"), systemImage: "folder")
                        .lineLimit(1).truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(SecondaryButtonStyle())
                Spacer()
                Button("Open output folder") {
                    try? FileManager.default.createDirectory(at: state.outputFolder, withIntermediateDirectories: true)
                    NSWorkspace.shared.open(state.outputFolder)
                }
                .buttonStyle(PrimaryButtonStyle())
                .frame(maxWidth: .infinity)
            }
            .frame(width: 320)
            .frame(maxHeight: .infinity, alignment: .top)
            .nvCard(padding: 20)
        }
        .padding(.init(top: 34, leading: 20, bottom: 20, trailing: 20))
    }

    /// Renders a short gradient test clip with the bundled FFmpeg using the selected preset.
    private func renderTest() async {
        errorText = nil
        guard let ffmpeg = BundledTools.url("ffmpeg") else {
            errorText = "The built-in FFmpeg was not found inside the app. Please download the latest build."
            return
        }
        let preset = ExportPreset.all.first { $0.id == state.exportPresetID } ?? ExportPreset.all[0]
        let (w, h) = state.aspect.size
        do {
            try FileManager.default.createDirectory(at: state.outputFolder, withIntermediateDirectories: true)
        } catch {
            errorText = "Couldn't create the output folder: \(error.localizedDescription)"
            return
        }
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let out = state.outputFolder.appendingPathComponent("North Visuals test \(stamp).\(preset.fileExtension)")
        rendering = true
        progressNote = "\(preset.name) · \(w) × \(h) · 5 s"
        let filter = "gradients=s=\(w)x\(h):c0=0xF3C4F7:c1=0x6E3A7C:c2=0x140B17:speed=0.02:d=5:r=30"
        var args = ["-y", "-hide_banner", "-f", "lavfi", "-i", filter]
        args += preset.ffmpegVideoArgs
        args += [out.path]
        let result = await BundledTools.run(ffmpeg, args)
        rendering = false
        if result.status == 0 {
            state.exports.insert(ExportItem(url: out, preset: preset.name, resolution: "\(w) × \(h)", date: Date()), at: 0)
            progressNote = "Done: \(out.lastPathComponent)"
        } else {
            progressNote = ""
            errorText = "FFmpeg failed (code \(result.status)):\n" + result.output.split(separator: "\n").suffix(4).joined(separator: "\n")
        }
    }
}

// MARK: - Settings

struct SettingsView: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var usage: UsageTracker
    @State private var keyField = ""
    @State private var keyStatus: String?
    @State private var checking = false
    @State private var toolVersions: [String: String] = [:]
    @AppStorage("nv.cleanVoice") private var cleanVoice = true
    @AppStorage("nv.wordCaptions") private var wordCaptions = true
    @AppStorage("nv.duckMusic") private var duckMusic = false
    @AppStorage("nv.memorySaver") private var memorySaver = ProcessInfo.processInfo.physicalMemory <= 8 * 1_073_741_824

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ScreenHeader(title: "Settings", subtitle: "Set up once. Everything else in North Visuals is built in.")
                HStack(alignment: .top, spacing: 18) {
                    VStack(spacing: 18) { geminiCard; usageCard }
                    VStack(spacing: 18) { audioCard; outputCard }
                    VStack(spacing: 18) { toolsCard; storageCard }
                }
            }
            .padding(.init(top: 34, leading: 20, bottom: 20, trailing: 20))
        }
        .task { await loadToolVersions() }
    }

    private func cardTitle(_ text: String) -> some View {
        Text(text).font(.system(size: 17, weight: .semibold))
    }

    private var geminiCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                cardTitle("Gemini API key")
                Spacer()
                Text(state.hasGeminiKey ? "● Connected" : "Not set")
                    .font(.system(size: 12.5))
                    .foregroundStyle(state.hasGeminiKey ? Color(hex: 0xA7F3C0) : NV.muted)
            }
            Text("Saved securely in your Mac's Keychain").font(.system(size: 13)).foregroundStyle(NV.muted)
            SecureField(state.hasGeminiKey ? "Key saved · paste a new one to replace" : "Paste your API key", text: $keyField)
                .textFieldStyle(.plain)
                .padding(.horizontal, 12).frame(height: 40)
                .background(RoundedRectangle(cornerRadius: 11).fill(NV.field))
                .overlay(RoundedRectangle(cornerRadius: 11).stroke(Color.white.opacity(0.1)))
            HStack(spacing: 8) {
                Button(checking ? "Checking…" : "Save and test") { Task { await saveAndTest() } }
                    .buttonStyle(PrimaryButtonStyle(height: 38))
                    .disabled(checking || (keyField.isEmpty && !state.hasGeminiKey))
                if state.hasGeminiKey {
                    Button("Remove") {
                        Keychain.delete()
                        state.hasGeminiKey = false
                        keyStatus = "Key removed."
                    }
                    .buttonStyle(SecondaryButtonStyle())
                }
            }
            if let keyStatus { Text(keyStatus).font(.system(size: 12.5)).foregroundStyle(NV.muted).textSelection(.enabled) }
            Link("Get a free key from Google AI Studio →", destination: URL(string: "https://aistudio.google.com/apikey")!)
                .font(.system(size: 13.5)).foregroundStyle(NV.pink)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .nvCard(padding: 20)
    }

    private var usageCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                cardTitle("Usage today")
                Spacer()
                Text("\(usage.used) of \(usage.dailyLimit) · \(Int(usage.fraction * 100))%")
                    .font(.system(size: 13.5)).foregroundStyle(NV.pink)
            }
            ProgressBar(value: usage.fraction, height: 8)
            Text("Resets at \(usage.resetText) (midnight Pacific time)").font(.system(size: 13)).foregroundStyle(NV.muted)
            Stepper(value: $usage.dailyLimit, in: 10...5000, step: 10) {
                Text("Daily limit: \(usage.dailyLimit) requests").font(.system(size: 13.5))
            }
            Text("Set this to the free-tier limit shown in your AI Studio account. On the free tier, Google may use your inputs to improve its products.")
                .font(.system(size: 12.5)).foregroundStyle(NV.muted)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .nvCard(padding: 20)
    }

    private var audioCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            cardTitle("Audio and captions")
            Toggle("Clean voiceover with ClearVoice", isOn: $cleanVoice)
            Toggle("Word-synced captions", isOn: $wordCaptions)
            Toggle("Duck music under voice", isOn: $duckMusic)
        }
        .toggleStyle(.switch).tint(NV.orchid)
        .font(.system(size: 14))
        .frame(maxWidth: .infinity, alignment: .leading)
        .nvCard(padding: 20)
    }

    private var outputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardTitle("Output defaults")
            Picker("Aspect ratio", selection: $state.aspect) {
                ForEach(AspectRatio.allCases) { Text($0.rawValue).tag($0) }
            }
            Picker("Format", selection: $state.exportPresetID) {
                ForEach(ExportPreset.all) { Text($0.name).tag($0.id) }
            }
            HStack {
                Text("Save to").font(.system(size: 13.5))
                Spacer()
                Button(state.outputFolder.lastPathComponent) {
                    if let url = FilePicker.pickFolder(message: "Choose where finished videos are saved") { state.outputFolder = url }
                }
                .buttonStyle(SecondaryButtonStyle())
            }
        }
        .font(.system(size: 13.5))
        .frame(maxWidth: .infinity, alignment: .leading)
        .nvCard(padding: 20)
    }

    private var toolsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            cardTitle("Built-in tools")
            ForEach(BundledTools.names, id: \.self) { name in
                HStack {
                    Text(name == "ffmpeg" ? "FFmpeg" : "FFprobe")
                    Spacer()
                    Text(toolVersions[name] == nil ? "Checking…" : (toolVersions[name] == "missing" ? "✕ Missing" : "✓ Ready"))
                        .foregroundStyle(toolVersions[name] == "missing" ? Color(hex: 0xFCA5A5) : NV.pink)
                }
                .font(.system(size: 14))
                .help(toolVersions[name] ?? "")
            }
            ForEach(["WhisperX · transcription", "ClearVoice · audio clean-up", "Hyperframes · rendering", "yt-dlp · link downloads"], id: \.self) { item in
                HStack {
                    Text(item)
                    Spacer()
                    Text("Next builds").foregroundStyle(NV.muted)
                }
                .font(.system(size: 14))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .nvCard(padding: 20)
    }

    private var storageCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            cardTitle("Performance")
            Toggle("Memory saver for 8 GB Macs", isOn: $memorySaver).toggleStyle(.switch).tint(NV.orchid)
            Text("Runs one heavy step at a time and frees memory between steps. Turned on automatically on 8 GB Macs.")
                .font(.system(size: 12.5)).foregroundStyle(NV.muted)
            Text("North Visuals \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "dev")")
                .font(.system(size: 12)).foregroundStyle(NV.faint)
        }
        .font(.system(size: 14))
        .frame(maxWidth: .infinity, alignment: .leading)
        .nvCard(padding: 20)
    }

    private func saveAndTest() async {
        checking = true
        defer { checking = false }
        let candidate = keyField.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = candidate.isEmpty ? (Keychain.load() ?? "") : candidate
        guard !key.isEmpty else { return }
        switch await GeminiClient.check(key: key) {
        case .valid:
            if !candidate.isEmpty {
                guard Keychain.save(candidate) else { keyStatus = "Couldn't save to Keychain."; return }
            }
            state.hasGeminiKey = true
            keyField = ""
            keyStatus = "Key works. You're connected to Gemini."
        case .invalid(let message):
            keyStatus = "Google rejected this key: \(message)"
        case .network(let message):
            keyStatus = "Couldn't reach Google: \(message)"
        }
    }

    private func loadToolVersions() async {
        for name in BundledTools.names {
            toolVersions[name] = await BundledTools.version(name) ?? "missing"
        }
    }
}
