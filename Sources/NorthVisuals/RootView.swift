import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct RootView: View {
    @EnvironmentObject var state: AppState

    var body: some View {
        ZStack {
            NV.background
            HStack(spacing: 0) {
                Sidebar()
                Group {
                    switch state.screen {
                    case .create: CreateView()
                    case .library: LibraryView()
                    case .styles: StylesView()
                    case .exports: ExportsView()
                    case .settings: SettingsView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .background(Color(hex: 0x160C1A, alpha: 0.55))
        }
        .foregroundStyle(NV.ink)
    }
}

struct Sidebar: View {
    @EnvironmentObject var state: AppState
    @EnvironmentObject var usage: UsageTracker

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            Spacer().frame(height: 22) // room for the window buttons
            HStack(spacing: 12) {
                LogoMark().frame(width: 40, height: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text("North Visuals").font(.system(size: 20, weight: .semibold))
                    Text("By Muhaimenun Amin Rafi").font(.system(size: 11.5)).foregroundStyle(NV.muted)
                }
            }
            .padding(.horizontal, 10)

            VStack(spacing: 4) {
                ForEach(Screen.allCases) { screen in
                    NavRow(screen: screen, selected: state.screen == screen) { state.screen = screen }
                }
            }

            Spacer()

            VStack(alignment: .leading, spacing: 9) {
                HStack {
                    Text("Gemini usage").font(.system(size: 13, weight: .medium))
                    Spacer()
                    Text("\(Int(usage.fraction * 100))%").font(.system(size: 13)).foregroundStyle(NV.pink)
                }
                ProgressBar(value: usage.fraction)
                HStack {
                    Text("\(usage.used) of \(usage.dailyLimit) today")
                    Spacer()
                    Text("Resets \(usage.resetText)")
                }
                .font(.system(size: 11.5))
                .foregroundStyle(NV.muted)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 14).fill(Color.white.opacity(0.05)))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.white.opacity(0.07)))
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 18)
        .frame(width: 240)
        .frame(maxHeight: .infinity)
        .background(Color(hex: 0x0C070E, alpha: 0.45))
        .overlay(alignment: .trailing) { Rectangle().fill(Color.white.opacity(0.06)).frame(width: 1) }
        .onAppear { usage.refresh() }
    }
}

struct NavRow: View {
    let screen: Screen
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: screen.icon).font(.system(size: 17)).frame(width: 22)
                Text(screen.title).font(.system(size: 15.5))
                Spacer()
            }
            .padding(.horizontal, 16)
            .frame(height: selected ? 50 : 46)
            .foregroundStyle(selected ? Color.white : NV.soft)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(selected
                          ? AnyShapeStyle(LinearGradient(colors: [NV.orchid.opacity(0.55), Color(hex: 0x783C8C, alpha: 0.45)],
                                                         startPoint: .leading, endPoint: .trailing))
                          : AnyShapeStyle(Color.clear))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(selected ? Color.white.opacity(0.12) : .clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct LogoMark: View {
    var body: some View {
        GeometryReader { geo in
            Path { p in
                let w = geo.size.width, h = geo.size.height
                p.move(to: CGPoint(x: w * 0.1, y: h * 0.82))
                p.addLine(to: CGPoint(x: w * 0.3, y: h * 0.18))
                p.addLine(to: CGPoint(x: w * 0.6, y: h * 0.75))
                p.addLine(to: CGPoint(x: w * 0.8, y: h * 0.18))
                p.addLine(to: CGPoint(x: w * 0.9, y: h * 0.3))
            }
            .stroke(LinearGradient(colors: [NV.orchid, NV.pink], startPoint: .leading, endPoint: .trailing),
                    style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
        }
    }
}

struct ProgressBar: View {
    let value: Double
    var height: CGFloat = 6
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.white.opacity(0.1))
                Capsule().fill(NV.lilac).frame(width: max(0, min(1, value)) * geo.size.width)
            }
        }
        .frame(height: height)
    }
}

// MARK: - File picking helpers

enum FilePicker {
    @MainActor
    static func pick(types: [UTType], multiple: Bool, message: String) -> [URL] {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = types
        panel.allowsMultipleSelection = multiple
        panel.canChooseDirectories = false
        panel.message = message
        return panel.runModal() == .OK ? panel.urls : []
    }

    @MainActor
    static func pickFolder(message: String) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        panel.message = message
        return panel.runModal() == .OK ? panel.url : nil
    }

    static let assetTypes: [UTType] = [.movie, .image, .audio, .font, .svg]
    static let videoTypes: [UTType] = [.movie]
    static let audioTypes: [UTType] = [.audio]
    static let scriptTypes: [UTType] = [.plainText, .rtf, .utf8PlainText]
}

/// Collects file URLs dropped from Finder.
func loadDroppedURLs(_ providers: [NSItemProvider], completion: @escaping @MainActor ([URL]) -> Void) -> Bool {
    let group = DispatchGroup()
    var urls: [URL] = []
    let lock = NSLock()
    for provider in providers where provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
        group.enter()
        _ = provider.loadObject(ofClass: URL.self) { url, _ in
            if let url {
                lock.lock(); urls.append(url); lock.unlock()
            }
            group.leave()
        }
    }
    group.notify(queue: .main) {
        let result = urls
        MainActor.assumeIsolated { completion(result) }
    }
    return !providers.isEmpty
}
