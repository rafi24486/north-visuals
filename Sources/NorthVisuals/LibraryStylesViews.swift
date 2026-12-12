import SwiftUI

// MARK: - Inspiration Library

struct LibraryView: View {
    @EnvironmentObject var state: AppState
    @State private var link = ""
    @State private var dropTargeted = false
    @State private var showNotice = false
    @State private var selected: Asset.ID?
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 16), count: 3)

    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            VStack(alignment: .leading, spacing: 20) {
                ScreenHeader(title: "Inspiration Library",
                             subtitle: "Drop reference videos. North Visuals learns their pacing, colours and motion.")

                HStack(spacing: 18) {
                    Image(systemName: "square.and.arrow.down").font(.system(size: 24)).foregroundStyle(NV.pink)
                        .frame(width: 56, height: 56)
                        .background(RoundedRectangle(cornerRadius: 16).fill(NV.orchid.opacity(0.2)))
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Drop video files here, or paste a link").font(.system(size: 16, weight: .medium))
                        HStack(spacing: 10) {
                            TextField("https://youtube.com/…  ·  Instagram  ·  TikTok  ·  Vimeo", text: $link)
                                .textFieldStyle(.plain)
                                .padding(.horizontal, 14).frame(height: 42)
                                .background(RoundedRectangle(cornerRadius: 12).fill(NV.field))
                                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.white.opacity(0.1)))
                            Button("Analyze") { showNotice = true }
                                .buttonStyle(PrimaryButtonStyle(height: 42))
                            Button("Choose files") {
                                state.addReferences(FilePicker.pick(types: FilePicker.videoTypes, multiple: true,
                                                                    message: "Choose reference videos"))
                            }
                            .buttonStyle(SecondaryButtonStyle())
                        }
                    }
                }
                .padding(22)
                .background(RoundedRectangle(cornerRadius: 18).fill(NV.orchid.opacity(dropTargeted ? 0.18 : 0.08)))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                    .foregroundStyle(NV.lilac.opacity(0.45)))
                .onDrop(of: [.fileURL], isTargeted: $dropTargeted) { providers in
                    loadDroppedURLs(providers) { urls in
                        state.addReferences(urls.filter { AssetKind.of($0) == .video })
                    }
                }

                if state.references.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "film.stack").font(.system(size: 34)).foregroundStyle(NV.lilac)
                        Text("No reference videos yet").font(.system(size: 16, weight: .medium))
                        Text("Add a few videos whose style you like. Each one becomes part of a style profile.")
                            .font(.system(size: 14)).foregroundStyle(NV.muted)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 16) {
                            ForEach(state.references) { ref in
                                Button { selected = ref.id } label: { ReferenceCard(asset: ref, selected: selected == ref.id) }
                                    .buttonStyle(.plain)
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            VStack(alignment: .leading, spacing: 14) {
                Text("Analysis").font(.system(size: 19, weight: .semibold))
                Text("Pacing, palette, typography, motion and text placement appear here after analysis.")
                    .font(.system(size: 14)).foregroundStyle(NV.muted)
                ForEach(["Pacing", "Energy", "Palette", "Typography", "Motion", "Text placement"], id: \.self) { row in
                    HStack {
                        Text(row).foregroundStyle(NV.muted)
                        Spacer()
                        Text("—")
                    }
                    .font(.system(size: 14))
                }
                Spacer()
                Button("Save to style profile") { showNotice = true }
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(maxWidth: .infinity)
            }
            .frame(width: 330)
            .frame(maxHeight: .infinity, alignment: .top)
            .nvCard(padding: 20)
        }
        .padding(.init(top: 34, leading: 20, bottom: 20, trailing: 20))
        .alert("Coming in Phase 4", isPresented: $showNotice) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("Video analysis with Gemini and link downloads with yt-dlp arrive in a later build. Your reference videos stay in the library until then.")
        }
    }
}

struct ReferenceCard: View {
    let asset: Asset
    let selected: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomTrailing) {
                LinearGradient(colors: [NV.lilac, Color(hex: 0x8A3FA0), Color(hex: 0x1B0D20)],
                               startPoint: .topLeading, endPoint: .bottomTrailing)
                Image(systemName: "play.circle").font(.system(size: 30)).foregroundStyle(.white.opacity(0.8))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(height: 130)
            VStack(alignment: .leading, spacing: 6) {
                Text(asset.url.deletingPathExtension().lastPathComponent).font(.system(size: 14.5, weight: .medium)).lineLimit(1)
                Text("Waiting for analysis").font(.system(size: 12.5)).foregroundStyle(NV.muted)
            }
            .padding(12)
        }
        .background(RoundedRectangle(cornerRadius: 16).fill(NV.card))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected ? NV.lilac : NV.stroke, lineWidth: selected ? 2 : 1))
    }
}

// MARK: - Style Profiles

struct StylesView: View {
    @EnvironmentObject var state: AppState
    @State private var editingID: StyleProfile.ID?
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 16), count: 3)

    private var editing: Binding<StyleProfile>? {
        guard let id = editingID ?? state.styles.first?.id,
              let index = state.styles.firstIndex(where: { $0.id == id }) else { return nil }
        return $state.styles[index]
    }

    var body: some View {
        HStack(alignment: .top, spacing: 22) {
            VStack(alignment: .leading, spacing: 20) {
                HStack(alignment: .bottom) {
                    ScreenHeader(title: "Style Profiles",
                                 subtitle: "Reusable looks built from your inspiration videos. Pick one when you generate.")
                    Spacer()
                    Button {
                        var copy = state.selectedStyle
                        copy = StyleProfile(name: copy.name + " copy", tags: copy.tags, cutsPerMinute: copy.cutsPerMinute,
                                            palette: copy.palette, motion: copy.motion, typography: copy.typography)
                        state.styles.append(copy)
                        editingID = copy.id
                    } label: { Label("New profile", systemImage: "plus") }
                        .buttonStyle(PrimaryButtonStyle())
                }
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 16) {
                        ForEach(state.styles) { style in
                            Button { editingID = style.id } label: {
                                StyleCard(style: style,
                                          isDefault: style.id == state.selectedStyleID,
                                          selected: style.id == (editingID ?? state.styles.first?.id))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

            if let style = editing {
                StyleEditor(style: style)
                    .frame(width: 350)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
        }
        .padding(.init(top: 34, leading: 20, bottom: 20, trailing: 20))
    }
}

struct StyleCard: View {
    let style: StyleProfile
    let isDefault: Bool
    let selected: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .topLeading) {
                LinearGradient(colors: style.palette.prefix(3).map { Color(hex: $0) },
                               startPoint: .topTrailing, endPoint: .bottomLeading)
                if isDefault {
                    Text("Default").font(.system(size: 12)).foregroundStyle(NV.pink)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 6).fill(Color.black.opacity(0.55)))
                        .padding(10)
                }
            }
            .frame(height: 110)
            VStack(alignment: .leading, spacing: 7) {
                Text(style.name).font(.system(size: 16.5, weight: .semibold))
                Text(style.tags).font(.system(size: 12.5)).foregroundStyle(NV.muted)
                HStack {
                    Text("\(style.cutsPerMinute) CPM").font(.system(size: 12.5))
                    Spacer()
                    ForEach(style.palette.prefix(4), id: \.self) { Swatch(color: Color(hex: $0), size: 14) }
                }
            }
            .padding(14)
        }
        .background(RoundedRectangle(cornerRadius: 16).fill(NV.card))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).stroke(selected ? NV.lilac : NV.stroke, lineWidth: selected ? 2 : 1))
    }
}

struct StyleEditor: View {
    @EnvironmentObject var state: AppState
    @Binding var style: StyleProfile
    private let allMotion = ["Kinetic text", "Snap zoom", "Smooth slide", "Whip pan", "Glitch", "Bounce", "Slow push", "Fade"]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                TextField("Name", text: $style.name).textFieldStyle(.plain).font(.system(size: 19, weight: .semibold))
                if style.id == state.selectedStyleID {
                    Text("Default").font(.system(size: 12)).foregroundStyle(NV.pink)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(RoundedRectangle(cornerRadius: 7).fill(NV.lilac.opacity(0.18)))
                }
            }
            Text("Colour palette").font(.system(size: 13.5)).foregroundStyle(NV.muted)
            HStack(spacing: 8) { ForEach(style.palette, id: \.self) { Swatch(color: Color(hex: $0), size: 38) } }

            HStack {
                Text("Pacing").foregroundStyle(NV.muted)
                Spacer()
                Text("\(style.cutsPerMinute) cuts / min")
            }
            .font(.system(size: 14))
            Slider(value: Binding(get: { Double(style.cutsPerMinute) }, set: { style.cutsPerMinute = Int($0) }), in: 5...90)
                .tint(NV.lilac)
            HStack { Text("Calm"); Spacer(); Text("Hyper") }.font(.system(size: 12)).foregroundStyle(NV.faint)

            Text("Typography").font(.system(size: 13.5)).foregroundStyle(NV.muted)
            TextField("Typography", text: $style.typography).textFieldStyle(.plain)
                .padding(.horizontal, 12).frame(height: 40)
                .background(RoundedRectangle(cornerRadius: 11).fill(Color.white.opacity(0.06)))

            Text("Motion style").font(.system(size: 13.5)).foregroundStyle(NV.muted)
            FlowChips(items: allMotion, selected: Set(style.motion)) { item in
                if let i = style.motion.firstIndex(of: item) { style.motion.remove(at: i) } else { style.motion.append(item) }
            }
            Spacer()
            HStack(spacing: 10) {
                Button("Set as default") { state.selectedStyleID = style.id }
                    .buttonStyle(SecondaryButtonStyle())
                Button("Use in Create") { state.selectedStyleID = style.id; state.screen = .create }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .nvCard(padding: 20)
    }
}

/// Simple wrapping row of toggle chips.
struct FlowChips: View {
    let items: [String]
    let selected: Set<String>
    let toggle: (String) -> Void
    private let columns = [GridItem(.adaptive(minimum: 96), spacing: 7)]

    var body: some View {
        LazyVGrid(columns: columns, alignment: .leading, spacing: 7) {
            ForEach(items, id: \.self) { item in
                let on = selected.contains(item)
                Button { toggle(item) } label: {
                    Text(item).font(.system(size: 12.5)).frame(maxWidth: .infinity).frame(height: 30)
                        .background(RoundedRectangle(cornerRadius: 9).fill(on ? NV.lilac.opacity(0.22) : Color.white.opacity(0.06)))
                        .overlay(RoundedRectangle(cornerRadius: 9).stroke(on ? NV.lilac.opacity(0.5) : NV.stroke))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
