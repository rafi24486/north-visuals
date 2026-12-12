import SwiftUI
import AppKit

struct CreateView: View {
    @EnvironmentObject var state: AppState
    @State private var showNotice = false
    @State private var noticeText = ""

    var body: some View {
        VStack(spacing: 16) {
            header
            HStack(alignment: .top, spacing: 22) {
                VStack(spacing: 16) {
                    PreviewPanel()
                    TimelinePanel()
                }
                .frame(maxWidth: .infinity)
                VStack(spacing: 16) {
                    MediaStylePanel()
                    RenderQueuePanel()
                    Spacer(minLength: 0)
                }
                .frame(width: 350)
            }
            .frame(maxHeight: .infinity)
            PromptBar(onGenerate: generate)
                .padding(.trailing, 372)
        }
        .padding(.init(top: 30, leading: 20, bottom: 18, trailing: 18))
        .alert("North Visuals", isPresented: $showNotice) {
            Button("OK", role: .cancel) {}
            if !state.hasGeminiKey {
                Button("Open Settings") { state.screen = .settings }
            }
        } message: { Text(noticeText) }
    }

    private var header: some View {
        HStack {
            HStack(spacing: 12) {
                Text("Create").foregroundStyle(NV.soft)
                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(NV.faint)
                Text("New Motion Graphic").fontWeight(.medium)
            }
            .font(.system(size: 17))
            Spacer()
            Label("Auto-save", systemImage: "icloud").font(.system(size: 14)).foregroundStyle(NV.soft)
            Button("Export") { state.screen = .exports }
                .buttonStyle(PrimaryButtonStyle())
        }
    }

    private func generate() {
        if !state.hasGeminiKey {
            noticeText = "Add your free Gemini API key in Settings first."
        } else if state.prompt.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            noticeText = "Describe your motion graphics in the prompt box first."
        } else {
            noticeText = "Your inputs are ready. AI generation arrives in the next build (Phase 2): scene planning with Gemini and rendering with Hyperframes."
        }
        showNotice = true
    }
}

// MARK: - Preview

struct PreviewPanel: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.black)
            GeometryReader { geo in
                let (w, h) = state.aspect.size
                let maxH = geo.size.height - 70
                let maxW = geo.size.width - 40
                let scale = min(maxH / CGFloat(h), maxW / CGFloat(w))
                VStack(spacing: 8) {
                    Image(systemName: "sparkles.tv").font(.system(size: 30)).foregroundStyle(NV.lilac)
                    Text("Your video appears here").font(.system(size: 14)).foregroundStyle(NV.muted)
                }
                .frame(width: CGFloat(w) * scale, height: CGFloat(h) * scale)
                .background(LinearGradient(colors: [Color(hex: 0x3A1A40), Color(hex: 0x12081A)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing))
                .position(x: geo.size.width / 2, y: (geo.size.height - 50) / 2)
            }
            VStack {
                HStack {
                    Text("Preview (4K)").font(.system(size: 14))
                        .padding(.horizontal, 12).frame(height: 34)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x1E1422, alpha: 0.9)))
                    Spacer()
                    Menu {
                        ForEach(AspectRatio.allCases) { a in Button(a.rawValue) { state.aspect = a } }
                    } label: {
                        Label(state.aspect.rawValue, systemImage: "rectangle.portrait")
                    }
                    .menuStyle(.borderlessButton)
                    .fixedSize()
                    .padding(.horizontal, 12).frame(height: 34)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex: 0x1E1422, alpha: 0.9)))
                }
                .padding(14)
                Spacer()
                HStack(spacing: 16) {
                    Image(systemName: "play.fill").font(.system(size: 17))
                    Text("0:00.00 / 0:00.00").font(.system(size: 14).monospacedDigit())
                    ProgressBar(value: 0, height: 4)
                    Image(systemName: "speaker.wave.2")
                    Text("4K").font(.system(size: 12)).padding(.horizontal, 7).padding(.vertical, 3)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.white.opacity(0.25)))
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                }
                .foregroundStyle(NV.ink)
                .padding(.horizontal, 18)
                .frame(height: 48)
                .background(Color(hex: 0x1C1220, alpha: 0.96))
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.1)))
        .frame(minHeight: 300, idealHeight: 400, maxHeight: 420)
    }
}

// MARK: - Timeline

struct TimelinePanel: View {
    @EnvironmentObject var state: AppState
    private let tracks: [(String, String)] = [("V1", "Motion GFX"), ("V2", "Assets"), ("A1", "Voiceover"), ("T1", "Captions"), ("A2", "Music")]

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 20) {
                Image(systemName: "arrow.uturn.backward")
                Image(systemName: "arrow.uturn.forward").foregroundStyle(NV.faint)
                Image(systemName: "scissors")
                Image(systemName: "crop")
                Spacer()
                Image(systemName: "minus.magnifyingglass")
                Image(systemName: "plus.magnifyingglass")
            }
            .font(.system(size: 15))
            .foregroundStyle(NV.soft)
            .padding(.horizontal, 16)
            .frame(height: 46)
            Divider().overlay(Color.white.opacity(0.06))

            HStack(alignment: .top, spacing: 6) {
                VStack(spacing: 8) {
                    Spacer().frame(height: 30)
                    ForEach(tracks, id: \.0) { track in
                        HStack(spacing: 10) {
                            Text(track.0).foregroundStyle(NV.muted).frame(width: 24, alignment: .leading)
                            Text(track.1)
                            Spacer()
                            Image(systemName: "eye")
                            Image(systemName: "lock.open")
                        }
                        .font(.system(size: 13.5))
                        .padding(.horizontal, 12)
                        .frame(height: 34)
                        .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.04)))
                    }
                }
                .frame(width: 220)

                VStack(spacing: 8) {
                    HStack {
                        ForEach(0..<8) { i in
                            Text("0:\(String(format: "%02d", i * 2))")
                            if i < 7 { Spacer() }
                        }
                    }
                    .font(.system(size: 12))
                    .foregroundStyle(NV.muted)
                    .frame(height: 30, alignment: .bottom)

                    ForEach(tracks, id: \.0) { track in
                        lane(for: track.0)
                    }
                }
            }
            .padding(.init(top: 4, leading: 10, bottom: 12, trailing: 14))
        }
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(hex: 0x201424, alpha: 0.7)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(NV.stroke))
        .frame(maxHeight: .infinity)
    }

    @ViewBuilder
    private func lane(for id: String) -> some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.03))
            switch id {
            case "V2" where !state.assets.isEmpty:
                HStack(spacing: 6) {
                    ForEach(state.assets.prefix(4)) { asset in
                        Text(asset.handle).font(.system(size: 12.5, weight: .medium)).lineLimit(1)
                            .padding(.horizontal, 10).frame(height: 34)
                            .background(RoundedRectangle(cornerRadius: 9).fill(Color(hex: 0x5E8CDC, alpha: 0.55)))
                    }
                }
            case "A1" where state.voiceoverURL != nil:
                Text(state.voiceoverURL!.lastPathComponent).font(.system(size: 12.5)).lineLimit(1)
                    .padding(.horizontal, 10).frame(maxWidth: .infinity, alignment: .leading).frame(height: 34)
                    .background(RoundedRectangle(cornerRadius: 9).fill(NV.orchid.opacity(0.35)))
            default:
                EmptyView()
            }
        }
        .frame(height: 34)
    }
}

// MARK: - Media bin / Style

struct MediaStylePanel: View {
    @EnvironmentObject var state: AppState
    @State private var tab = 0
    @State private var dropTargeted = false
    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Picker("", selection: $tab) {
                    Text("Media").tag(0)
                    Text("Style").tag(1)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 160)
                Spacer()
                if tab == 0 {
                    Button {
                        state.addAssets(FilePicker.pick(types: FilePicker.assetTypes, multiple: true,
                                                        message: "Choose footage, images, logos, fonts or sounds"))
                    } label: { Label("Import", systemImage: "plus") }
                        .buttonStyle(SecondaryButtonStyle())
                }
            }

            if tab == 0 {
                if state.assets.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "square.and.arrow.down.on.square").font(.system(size: 26)).foregroundStyle(NV.lilac)
                        Text("Drop footage, product photos, logos or pop-up graphics here")
                            .font(.system(size: 13)).foregroundStyle(NV.muted).multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, minHeight: 200)
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 10) {
                            ForEach(state.assets) { AssetCard(asset: $0) }
                        }
                    }
                    .frame(maxHeight: 250)
                }
                Text("Type @ in the prompt to use an asset")
                    .font(.system(size: 12.5)).foregroundStyle(NV.muted)
                    .frame(maxWidth: .infinity).padding(10)
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(style: StrokeStyle(lineWidth: 1.2, dash: [5, 4]))
                        .foregroundStyle(NV.lilac.opacity(0.35)))
            } else {
                StyleSummary(style: state.selectedStyle)
            }
        }
        .nvCard()
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(dropTargeted ? NV.lilac : .clear, lineWidth: 2))
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            loadDroppedURLs(providers) { urls in state.addAssets(urls); tab = 0 }
        }
    }
}

struct AssetCard: View {
    let asset: Asset
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack {
                Color.white.opacity(0.06)
                if asset.kind == .image, let image = NSImage(contentsOf: asset.url) {
                    Image(nsImage: image).resizable().scaledToFit().padding(4)
                } else {
                    Image(systemName: asset.kind.icon).font(.system(size: 22)).foregroundStyle(NV.lilac)
                }
            }
            .frame(height: 64)
            VStack(alignment: .leading, spacing: 2) {
                Text(asset.handle).font(.system(size: 12.5, weight: .medium)).foregroundStyle(NV.pink).lineLimit(1)
                Text(asset.url.pathExtension.uppercased()).font(.system(size: 11)).foregroundStyle(NV.muted)
            }
            .padding(8)
        }
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.05)))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.07)))
        .help(asset.url.path)
    }
}

struct StyleSummary: View {
    let style: StyleProfile
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(LinearGradient(colors: style.palette.prefix(3).map { Color(hex: $0) },
                                         startPoint: .topTrailing, endPoint: .bottomLeading))
                    .frame(width: 100, height: 64)
                VStack(alignment: .leading, spacing: 5) {
                    Text(style.name).font(.system(size: 16, weight: .semibold))
                    Text(style.tags).font(.system(size: 12.5)).foregroundStyle(NV.muted)
                }
            }
            Text("Color Palette").font(.system(size: 13.5))
            HStack(spacing: 8) { ForEach(style.palette, id: \.self) { Swatch(color: Color(hex: $0), size: 34) } }
            HStack {
                Text("Pacing (Cuts per Minute)").font(.system(size: 13.5))
                Spacer()
                Text("≈ \(style.cutsPerMinute) CPM").font(.system(size: 13.5))
            }
        }
    }
}

// MARK: - Render queue

struct RenderQueuePanel: View {
    private let steps = [("Transcribe", "WhisperX"), ("Clean Audio", "ClearVoice"), ("Animate", "Hyperframes"), ("Export", "FFmpeg")]
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Render Queue").font(.system(size: 18, weight: .semibold)).padding(.bottom, 8)
            ForEach(steps, id: \.0) { step in
                HStack(spacing: 14) {
                    Circle().strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                        .foregroundStyle(Color.white.opacity(0.3)).frame(width: 28, height: 28)
                    Text(step.0) + Text(" (\(step.1))").foregroundColor(NV.muted)
                    Spacer()
                    Text("Waiting").foregroundStyle(NV.muted)
                }
                .font(.system(size: 14))
                .frame(height: 42)
            }
        }
        .nvCard()
    }
}

// MARK: - Prompt bar

struct PromptBar: View {
    @EnvironmentObject var state: AppState
    let onGenerate: () -> Void

    private var mentionQuery: String? {
        guard let last = state.prompt.split(separator: " ", omittingEmptySubsequences: false).last,
              last.hasPrefix("@") else { return nil }
        return String(last.dropFirst()).lowercased()
    }

    private var suggestions: [Asset] {
        guard let q = mentionQuery else { return [] }
        return state.assets.filter { q.isEmpty || $0.handle.dropFirst().lowercased().hasPrefix(q) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !suggestions.isEmpty {
                HStack(spacing: 6) {
                    ForEach(suggestions.prefix(6)) { asset in
                        Button {
                            insert(asset.handle)
                        } label: {
                            Label(asset.handle, systemImage: asset.kind.icon)
                        }
                        .buttonStyle(ChipButtonStyle(highlighted: true))
                    }
                }
            }
            VStack(spacing: 14) {
                HStack(alignment: .top, spacing: 14) {
                    Image(systemName: "sparkles").font(.system(size: 20)).foregroundStyle(NV.pink).padding(.top, 2)
                    TextField("Describe your motion graphics… type @ to use an asset", text: $state.prompt, axis: .vertical)
                        .textFieldStyle(.plain)
                        .font(.system(size: 17))
                        .lineLimit(1...3)
                }
                HStack(spacing: 8) {
                    Button {
                        state.scriptURL = FilePicker.pick(types: FilePicker.scriptTypes, multiple: false, message: "Choose your script").first ?? state.scriptURL
                    } label: { Label(state.scriptURL?.lastPathComponent ?? "Script", systemImage: "doc.text").lineLimit(1) }
                        .buttonStyle(ChipButtonStyle(highlighted: state.scriptURL != nil))

                    Button {
                        state.voiceoverURL = FilePicker.pick(types: FilePicker.audioTypes, multiple: false, message: "Choose your voiceover").first ?? state.voiceoverURL
                    } label: { Label(state.voiceoverURL?.lastPathComponent ?? "Voiceover", systemImage: "mic").lineLimit(1) }
                        .buttonStyle(ChipButtonStyle(highlighted: state.voiceoverURL != nil))

                    Button {
                        state.addAssets(FilePicker.pick(types: FilePicker.assetTypes, multiple: true, message: "Choose assets for this video"))
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "square.grid.2x2")
                            Text("Assets")
                            if !state.assets.isEmpty {
                                Text("\(state.assets.count)").font(.system(size: 12))
                                    .padding(.horizontal, 6).background(Capsule().fill(Color.black.opacity(0.3)))
                            }
                        }
                    }
                    .buttonStyle(ChipButtonStyle(highlighted: !state.assets.isEmpty))

                    Menu {
                        ForEach(state.styles) { style in Button(style.name) { state.selectedStyleID = style.id } }
                    } label: { Label("Style: \(state.selectedStyle.name)", systemImage: "square.3.layers.3d") }
                        .menuStyle(.borderlessButton).fixedSize()
                        .padding(.horizontal, 12).frame(height: 38)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.07)))

                    Menu {
                        ForEach(AspectRatio.allCases) { a in Button(a.rawValue) { state.aspect = a } }
                    } label: { Label(state.aspect.rawValue, systemImage: "rectangle.portrait") }
                        .menuStyle(.borderlessButton).fixedSize()
                        .padding(.horizontal, 12).frame(height: 38)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.white.opacity(0.07)))

                    Spacer(minLength: 8)
                    Button(action: onGenerate) { Label("Generate", systemImage: "sparkles") }
                        .buttonStyle(PrimaryButtonStyle(height: 48))
                        .keyboardShortcut(.return, modifiers: .command)
                }
            }
            .padding(.init(top: 16, leading: 20, bottom: 14, trailing: 16))
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color(hex: 0x28182C, alpha: 0.78)))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).stroke(Color.white.opacity(0.1)))
        }
    }

    private func insert(_ handle: String) {
        var parts = state.prompt.split(separator: " ", omittingEmptySubsequences: false).map(String.init)
        if parts.isEmpty { parts = [""] }
        parts[parts.count - 1] = handle
        state.prompt = parts.joined(separator: " ") + " "
    }
}
