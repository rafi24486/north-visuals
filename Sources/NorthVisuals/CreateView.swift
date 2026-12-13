import SwiftUI
import AppKit
import AVKit

struct CreateView: View {
    @EnvironmentObject var state: AppState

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
            PromptBar(onGenerate: { Task { await state.generate() } })
                .padding(.trailing, 372)
        }
        .padding(.init(top: 30, leading: 20, bottom: 18, trailing: 18))
        .alert("Something needs attention", isPresented: Binding(
            get: { state.lastError != nil },
            set: { if !$0 { state.lastError = nil } })) {
            Button("OK", role: .cancel) {}
            if !state.hasGeminiKey { Button("Open Settings") { state.screen = .settings } }
        } message: { Text(state.lastError ?? "") }
        .alert("Export finished", isPresented: Binding(
            get: { state.exportMessage != nil },
            set: { if !$0 { state.exportMessage = nil } })) {
            Button("Show in Exports") { state.screen = .exports }
            Button("OK", role: .cancel) {}
        } message: { Text(state.exportMessage ?? "") }
    }

    private var header: some View {
        HStack {
            HStack(spacing: 12) {
                Text("Create").foregroundStyle(NV.soft)
                Image(systemName: "chevron.right").font(.system(size: 12)).foregroundStyle(NV.faint)
                Text(state.doc?.title ?? "New Motion Graphic").fontWeight(.medium).lineLimit(1)
            }
            .font(.system(size: 17))
            Spacer()
            if state.needsUpdate {
                Button { Task { await state.renderPreview() } } label: { Label("Update preview", systemImage: "arrow.clockwise") }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(state.isBusy)
            }
            Button("New") { state.newProject() }
                .buttonStyle(SecondaryButtonStyle())
                .disabled(state.isBusy)
            Button("Export") { Task { await state.exportVideo() } }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(state.doc == nil || state.isBusy)
                .opacity(state.doc == nil ? 0.5 : 1)
        }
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
                let maxH = geo.size.height - 70 + 40
                let maxW = geo.size.width - 40
                let scale = min(maxH / CGFloat(h), maxW / CGFloat(w))
                Group {
                    if let url = state.previewURL {
                        PlayerView(url: url)
                    } else {
                        VStack(spacing: 8) {
                            if state.isBusy {
                                ProgressView().controlSize(.large)
                                Text("Creating your video…").font(.system(size: 14)).foregroundStyle(NV.muted)
                            } else {
                                Image(systemName: "sparkles.tv").font(.system(size: 30)).foregroundStyle(NV.lilac)
                                Text("Your video appears here").font(.system(size: 14)).foregroundStyle(NV.muted)
                            }
                        }
                    }
                }
                .frame(width: CGFloat(w) * scale, height: CGFloat(h) * scale)
                .background(LinearGradient(colors: [Color(hex: 0x3A1A40), Color(hex: 0x12081A)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing))
                .position(x: geo.size.width / 2, y: geo.size.height / 2 + 12)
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
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(Color.white.opacity(0.1)))
        .frame(minHeight: 300, idealHeight: 400, maxHeight: 420)
    }
}

struct PlayerView: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> AVPlayerView {
        let view = AVPlayerView()
        view.controlsStyle = .floating
        view.player = AVPlayer(url: url)
        view.player?.play()
        return view
    }
    func updateNSView(_ view: AVPlayerView, context: Context) {
        if (view.player?.currentItem?.asset as? AVURLAsset)?.url != url {
            view.player = AVPlayer(url: url)
            view.player?.play()
        }
    }
}

// MARK: - Timeline

struct TimelinePanel: View {
    @EnvironmentObject var state: AppState
    private let tracks: [(String, String)] = [("V1", "Motion GFX"), ("V2", "Assets"), ("T1", "Captions"), ("A1", "Voiceover"), ("A2", "Music")]

    private var total: Double { max(1, state.doc?.effectiveDuration ?? 15) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 20) {
                Button { state.deleteSelectedLayer() } label: { Image(systemName: "trash") }
                    .disabled(state.selectedLayerID == nil)
                    .help("Delete selected clip")
                Text(state.doc == nil ? "Generate a video to fill the timeline" : "Drag clips to retime · click a clip to edit it")
                    .font(.system(size: 13)).foregroundStyle(NV.muted)
                Spacer()
                Text(String(format: "%.1f s", total)).font(.system(size: 13).monospacedDigit()).foregroundStyle(NV.muted)
            }
            .buttonStyle(.plain)
            .font(.system(size: 15))
            .foregroundStyle(NV.soft)
            .padding(.horizontal, 16)
            .frame(height: 44)
            Divider().overlay(Color.white.opacity(0.06))

            HStack(alignment: .top, spacing: 6) {
                VStack(spacing: 8) {
                    Spacer().frame(height: 26)
                    ForEach(tracks, id: \.0) { track in
                        HStack(spacing: 10) {
                            Text(track.0).foregroundStyle(NV.muted).frame(width: 24, alignment: .leading)
                            Text(track.1)
                            Spacer()
                        }
                        .font(.system(size: 13.5))
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.04)))
                    }
                }
                .frame(width: 170)

                GeometryReader { geo in
                    let width = geo.size.width
                    VStack(spacing: 8) {
                        ruler(width: width)
                        lane(width: width) { $0.kind == .text || $0.kind == .shape }
                        lane(width: width) { $0.kind == .asset }
                        lane(width: width) { $0.kind == .caption }
                        audioLane(width: width, name: state.voiceoverURL?.lastPathComponent)
                        audioLane(width: width, name: nil)
                    }
                }
            }
            .padding(.init(top: 4, leading: 10, bottom: 12, trailing: 14))
        }
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color(hex: 0x201424, alpha: 0.7)))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).stroke(NV.stroke))
        .frame(maxHeight: .infinity)
    }

    private func ruler(width: CGFloat) -> some View {
        let step = total > 40 ? 10.0 : (total > 16 ? 5.0 : 2.0)
        let marks = Array(stride(from: 0.0, through: total, by: step))
        return ZStack(alignment: .topLeading) {
            ForEach(marks, id: \.self) { t in
                Text(String(format: "0:%02d", Int(t)))
                    .font(.system(size: 11.5)).foregroundStyle(NV.muted)
                    .position(x: min(width - 14, max(14, CGFloat(t / total) * width)), y: 12)
            }
        }
        .frame(height: 26)
    }

    private func lane(width: CGFloat, _ include: @escaping (Layer) -> Bool) -> some View {
        let layers = (state.doc?.layers ?? []).filter(include)
        return ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.03))
            ForEach(layers) { layer in
                ClipView(layer: layer, total: total, laneWidth: width,
                         selected: state.selectedLayerID == layer.id)
            }
        }
        .frame(height: 32)
    }

    private func audioLane(width: CGFloat, name: String?) -> some View {
        ZStack(alignment: .leading) {
            RoundedRectangle(cornerRadius: 9).fill(Color.white.opacity(0.03))
            if let name {
                HStack(spacing: 2) {
                    ForEach(0..<60, id: \.self) { i in
                        Capsule().fill(NV.lilac.opacity(0.8))
                            .frame(width: 2, height: CGFloat(6 + abs(sin(Double(i) * 0.9) * cos(Double(i) * 0.37)) * 20))
                        Spacer(minLength: 0)
                    }
                }
                .padding(.horizontal, 8)
                .frame(height: 32)
                .background(RoundedRectangle(cornerRadius: 9).fill(NV.orchid.opacity(0.28)))
                .overlay(alignment: .leading) {
                    Text(name).font(.system(size: 11)).padding(.leading, 8).lineLimit(1).foregroundStyle(.white.opacity(0.85))
                }
            }
        }
        .frame(height: 32)
    }
}

/// One clip on the timeline. Drag to move, click to select.
struct ClipView: View {
    @EnvironmentObject var state: AppState
    let layer: Layer
    let total: Double
    let laneWidth: CGFloat
    let selected: Bool
    @State private var dragOffset: CGFloat = 0

    private var color: Color {
        switch layer.kind {
        case .asset: return Color(hex: 0x5E8CDC)
        case .caption: return Color(hex: 0x7A4A86)
        case .shape: return Color(hex: 0x9C55AE)
        case .text: return NV.orchid
        }
    }

    var body: some View {
        let x = CGFloat(layer.start / total) * laneWidth
        let w = max(10, CGFloat(layer.duration / total) * laneWidth)
        Text(layer.label)
            .font(.system(size: 11.5, weight: .medium))
            .lineLimit(1)
            .padding(.horizontal, 6)
            .frame(width: w, height: 28, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 7).fill(color.opacity(0.75)))
            .overlay(RoundedRectangle(cornerRadius: 7).stroke(selected ? Color.white : Color.white.opacity(0.2), lineWidth: selected ? 2 : 1))
            .offset(x: x + dragOffset)
            .onTapGesture { state.selectedLayerID = layer.id }
            .gesture(
                DragGesture(minimumDistance: 3)
                    .onChanged { value in dragOffset = value.translation.width }
                    .onEnded { value in
                        let delta = Double(value.translation.width / laneWidth) * total
                        var updated = layer
                        updated.start = max(0, min(total - layer.duration, layer.start + delta))
                        dragOffset = 0
                        state.selectedLayerID = layer.id
                        state.updateLayer(updated)
                    }
            )
            .help("\(layer.label) · \(String(format: "%.1f", layer.start))s – \(String(format: "%.1f", layer.start + layer.duration))s")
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
                    Text("Clip").tag(2)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 210)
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
            } else if tab == 1 {
                StyleSummary(style: state.selectedStyle)
            } else {
                LayerEditor()
            }
        }
        .nvCard()
        .onChange(of: state.selectedLayerID) { _, id in if id != nil { tab = 2 } }
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(dropTargeted ? NV.lilac : .clear, lineWidth: 2))
        .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
            loadDroppedURLs(providers) { urls in state.addAssets(urls); tab = 0 }
        }
    }
}

struct LayerEditor: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        if let index = state.selectedLayerIndex, let layer = state.doc?.layers[index] {
            let binding = Binding<Layer>(get: { state.doc?.layers[index] ?? layer }, set: { state.updateLayer($0) })
            VStack(alignment: .leading, spacing: 10) {
                Text("\(layer.kind.rawValue.capitalized) clip").font(.system(size: 15, weight: .semibold))
                if layer.kind == .text || layer.kind == .caption {
                    TextField("Text", text: Binding(get: { binding.wrappedValue.text ?? "" }, set: { binding.wrappedValue.text = $0 }))
                        .textFieldStyle(.roundedBorder)
                }
                HStack {
                    Text("Start").foregroundStyle(NV.muted)
                    Stepper(String(format: "%.1f s", layer.start), value: binding.start, in: 0...600, step: 0.1)
                }
                HStack {
                    Text("Length").foregroundStyle(NV.muted)
                    Stepper(String(format: "%.1f s", layer.duration), value: binding.duration, in: 0.3...600, step: 0.1)
                }
                Picker("Animate in", selection: binding.animIn) { ForEach(Layer.animInOptions, id: \.self) { Text($0).tag($0) } }
                Picker("Animate out", selection: binding.animOut) { ForEach(Layer.animOutOptions, id: \.self) { Text($0).tag($0) } }
                Picker("Emphasis", selection: binding.emphasis) { ForEach(Layer.emphasisOptions, id: \.self) { Text($0).tag($0) } }
                if layer.kind != .asset {
                    HStack {
                        Text("Colour").foregroundStyle(NV.muted)
                        TextField("#FFFFFF", text: Binding(get: { binding.wrappedValue.color ?? "" }, set: { binding.wrappedValue.color = $0 }))
                            .textFieldStyle(.roundedBorder).frame(width: 110)
                    }
                }
                Text("Press Update preview to see changes.").font(.system(size: 12)).foregroundStyle(NV.faint)
            }
            .font(.system(size: 13.5))
        } else {
            Text("Click a clip on the timeline to edit it.")
                .font(.system(size: 13)).foregroundStyle(NV.muted)
                .frame(maxWidth: .infinity, minHeight: 200)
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
    @EnvironmentObject var state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Render Queue").font(.system(size: 18, weight: .semibold)).padding(.bottom, 8)
            ForEach(PipelineStep.allCases) { step in
                let status = state.steps[step] ?? .waiting
                HStack(spacing: 14) {
                    icon(for: status).frame(width: 28, height: 28)
                    Text(step.title) + Text(" (\(step.tool))").foregroundColor(NV.muted)
                    Spacer()
                    Text(label(for: status)).foregroundStyle(NV.muted).monospacedDigit()
                }
                .font(.system(size: 14))
                .frame(height: 42)
            }
            Text("Transcribe (WhisperX) and Clean Audio (ClearVoice) arrive in Phase 3.")
                .font(.system(size: 11.5)).foregroundStyle(NV.faint).padding(.top, 4)
        }
        .nvCard()
    }

    @ViewBuilder
    private func icon(for status: StepState) -> some View {
        switch status {
        case .waiting:
            Circle().strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [3, 3])).foregroundStyle(Color.white.opacity(0.3))
        case .running(let fraction):
            if let fraction {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.12), lineWidth: 3)
                    Circle().trim(from: 0, to: fraction).stroke(NV.lilac, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                }
            } else {
                ProgressView().controlSize(.small)
            }
        case .done:
            Image(systemName: "checkmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                .frame(width: 28, height: 28).background(Circle().fill(NV.orchid))
        case .failed:
            Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(.white)
                .frame(width: 28, height: 28).background(Circle().fill(Color(hex: 0xB91C1C)))
        }
    }

    private func label(for status: StepState) -> String {
        switch status {
        case .waiting: return "Waiting"
        case .running(let f): return f.map { "\(Int($0 * 100))%" } ?? "Working…"
        case .done(let t): return "✓ \(t)"
        case .failed: return "Failed"
        }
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
                    Button(action: onGenerate) {
                        if state.isBusy { HStack(spacing: 8) { ProgressView().controlSize(.small); Text("Working…") } }
                        else { Label(state.doc == nil ? "Generate" : "Regenerate", systemImage: "sparkles") }
                    }
                        .buttonStyle(PrimaryButtonStyle(height: 48))
                        .disabled(state.isBusy)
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
