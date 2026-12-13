import SwiftUI
import UniformTypeIdentifiers

enum Screen: String, CaseIterable, Identifiable {
    case create, library, styles, exports, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .create: return "Create"
        case .library: return "Inspiration Library"
        case .styles: return "Style Profiles"
        case .exports: return "Exports"
        case .settings: return "Settings"
        }
    }
    var icon: String {
        switch self {
        case .create: return "sparkles"
        case .library: return "photo.on.rectangle"
        case .styles: return "square.3.layers.3d"
        case .exports: return "square.and.arrow.up"
        case .settings: return "gearshape"
        }
    }
}

enum AssetKind: String {
    case video, image, audio, font, other

    static func of(_ url: URL) -> AssetKind {
        guard let type = UTType(filenameExtension: url.pathExtension.lowercased()) else { return .other }
        if type.conforms(to: .movie) || type.conforms(to: .video) { return .video }
        if type.conforms(to: .image) { return .image }
        if type.conforms(to: .audio) { return .audio }
        if type.conforms(to: .font) { return .font }
        return .other
    }

    var icon: String {
        switch self {
        case .video: return "film"
        case .image: return "photo"
        case .audio: return "waveform"
        case .font: return "textformat"
        case .other: return "doc"
        }
    }
}

struct Asset: Identifiable, Hashable {
    let id = UUID()
    let url: URL
    let handle: String
    let kind: AssetKind
}

struct StyleProfile: Identifiable, Hashable {
    let id = UUID()
    var name: String
    var tags: String
    var cutsPerMinute: Int
    var palette: [UInt32]
    var motion: [String]
    var typography: String

    static let presets: [StyleProfile] = [
        StyleProfile(name: "Fast Kinetic", tags: "Bold · Dynamic · Modern", cutsPerMinute: 48,
                     palette: [0xF0C6F6, 0xC77DD8, 0x6E3A7C, 0x43234D, 0x120A14],
                     motion: ["Kinetic text", "Snap zoom", "Whip pan"], typography: "Heavy sans · all caps"),
        StyleProfile(name: "Clean Corporate", tags: "Minimal · Trustworthy · Bright", cutsPerMinute: 18,
                     palette: [0x7DD3FC, 0xF8FAFC, 0x1E3A8A, 0x0B1026],
                     motion: ["Smooth slide", "Fade"], typography: "Geometric sans · sentence case"),
        StyleProfile(name: "Luxury Slow", tags: "Elegant · Calm · Warm", cutsPerMinute: 9,
                     palette: [0xF5DEB3, 0x8B6B3E, 0x1A120A],
                     motion: ["Slow push", "Fade"], typography: "Serif display · spaced caps"),
        StyleProfile(name: "Street Promo", tags: "Loud · Punchy · Urban", cutsPerMinute: 60,
                     palette: [0xFDE047, 0xF97316, 0x3B0A0A],
                     motion: ["Glitch", "Snap zoom", "Bounce"], typography: "Condensed sans · all caps"),
        StyleProfile(name: "Food & Cafe", tags: "Warm · Friendly · Tasty", cutsPerMinute: 34,
                     palette: [0xFCA5A5, 0xFEF3C7, 0xB91C1C],
                     motion: ["Bounce", "Smooth slide"], typography: "Rounded sans · sentence case")
    ]
}

struct ExportPreset: Identifiable, Hashable {
    let id: String
    let name: String
    let detail: String
    let fileExtension: String
    let ffmpegVideoArgs: [String]

    static let all: [ExportPreset] = [
        ExportPreset(id: "h264", name: "MP4 · H.264", detail: "Social and web · smallest files", fileExtension: "mp4",
                     ffmpegVideoArgs: ["-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18"]),
        ExportPreset(id: "hevc", name: "MP4 · HEVC", detail: "Same quality, about half the size", fileExtension: "mp4",
                     ffmpegVideoArgs: ["-c:v", "hevc_videotoolbox", "-q:v", "65", "-tag:v", "hvc1"]),
        ExportPreset(id: "prores", name: "ProRes 422", detail: "For editing in Premiere Pro", fileExtension: "mov",
                     ffmpegVideoArgs: ["-c:v", "prores_videotoolbox", "-profile:v", "2"]),
        ExportPreset(id: "alpha", name: "MOV · with alpha", detail: "Transparent graphics over footage", fileExtension: "mov",
                     ffmpegVideoArgs: ["-c:v", "prores_ks", "-profile:v", "4444", "-pix_fmt", "yuva444p10le"])
    ]
}

struct ExportItem: Identifiable, Hashable {
    let id = UUID()
    let url: URL
    let preset: String
    let resolution: String
    let date: Date
    var sizeText: String {
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }
}

enum AspectRatio: String, CaseIterable, Identifiable {
    case vertical = "9:16", landscape = "16:9", square = "1:1", portrait = "4:5"
    var id: String { rawValue }
    var size: (Int, Int) {
        switch self {
        case .vertical: return (1080, 1920)
        case .landscape: return (1920, 1080)
        case .square: return (1080, 1080)
        case .portrait: return (1080, 1350)
        }
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var screen: Screen = .create
    @Published var prompt = ""
    @Published var scriptURL: URL?
    @Published var voiceoverURL: URL?
    @Published var assets: [Asset] = []
    @Published var references: [Asset] = []
    @Published var styles: [StyleProfile] = StyleProfile.presets
    @Published var selectedStyleID: UUID
    @Published var aspect: AspectRatio = .vertical
    @Published var exportPresetID = "h264"
    @Published var exports: [ExportItem] = []
    @Published var outputFolder: URL
    @Published var hasGeminiKey: Bool

    // Generation (Phase 2)
    @Published var doc: SceneDoc?
    @Published var previewURL: URL?
    @Published var steps: [PipelineStep: StepState] = [:]
    @Published var isBusy = false
    @Published var lastError: String?
    @Published var selectedLayerID: String?
    @Published var needsUpdate = false
    @Published var exportMessage: String?
    var projectID = UUID()

    let usage = UsageTracker()

    init() {
        selectedStyleID = StyleProfile.presets[0].id
        hasGeminiKey = Keychain.load() != nil
        let movies = FileManager.default.urls(for: .moviesDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSHomeDirectory())
        outputFolder = movies.appendingPathComponent("North Visuals", isDirectory: true)
    }

    var selectedStyle: StyleProfile {
        styles.first { $0.id == selectedStyleID } ?? styles[0]
    }

    func newProject() {
        doc = nil
        previewURL = nil
        steps = [:]
        lastError = nil
        selectedLayerID = nil
        needsUpdate = false
        projectID = UUID()
        prompt = ""
        scriptURL = nil
        voiceoverURL = nil
        assets = []
        screen = .create
    }

    /// Adds files to the Media bin, giving each a unique @handle.
    func addAssets(_ urls: [URL]) {
        for url in urls where !assets.contains(where: { $0.url == url }) {
            assets.append(Asset(url: url, handle: uniqueHandle(for: url, in: assets), kind: AssetKind.of(url)))
        }
    }

    func addReferences(_ urls: [URL]) {
        for url in urls where !references.contains(where: { $0.url == url }) {
            references.append(Asset(url: url, handle: uniqueHandle(for: url, in: references), kind: AssetKind.of(url)))
        }
    }

    private func uniqueHandle(for url: URL, in list: [Asset]) -> String {
        let stem = url.deletingPathExtension().lastPathComponent.lowercased()
        let cleaned = stem.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : "-" }
        var base = String(cleaned).split(separator: "-").joined(separator: "-")
        if base.isEmpty { base = "asset" }
        var handle = "@" + base
        var n = 2
        while list.contains(where: { $0.handle == handle }) {
            handle = "@\(base)-\(n)"
            n += 1
        }
        return handle
    }
}

enum PipelineStep: String, CaseIterable, Identifiable {
    case plan, build, animate, export
    var id: String { rawValue }
    var title: String {
        switch self {
        case .plan: return "Plan scenes"
        case .build: return "Build composition"
        case .animate: return "Animate"
        case .export: return "Export"
        }
    }
    var tool: String {
        switch self {
        case .plan: return "Gemini"
        case .build: return "North Visuals"
        case .animate: return "Hyperframes"
        case .export: return "FFmpeg"
        }
    }
}

enum StepState: Equatable {
    case waiting
    case running(Double?)
    case done(String)
    case failed
}
