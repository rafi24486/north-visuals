import Foundation
import Security

// MARK: - Keychain

enum Keychain {
    private static let service = "com.rafi24486.northvisuals"
    private static let account = "gemini-api-key"

    static func save(_ key: String) -> Bool {
        delete()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: Data(key.utf8)
        ]
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    static func load() -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess,
              let data = item as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    @discardableResult
    static func delete() -> Bool {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        return SecItemDelete(query as CFDictionary) == errSecSuccess
    }
}

// MARK: - Gemini

enum GeminiClient {
    enum KeyCheck: Equatable {
        case valid
        case invalid(String)
        case network(String)
    }

    /// Checks a key by listing models. This does not use generation quota.
    static func check(key: String) async -> KeyCheck {
        var components = URLComponents(string: "https://generativelanguage.googleapis.com/v1beta/models")!
        components.queryItems = [URLQueryItem(name: "pageSize", value: "1")]
        var request = URLRequest(url: components.url!)
        request.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        request.timeoutInterval = 15
        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            let code = (response as? HTTPURLResponse)?.statusCode ?? 0
            if code == 200 { return .valid }
            let message = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])
                .flatMap { $0["error"] as? [String: Any] }
                .flatMap { $0["message"] as? String } ?? "HTTP \(code)"
            return .invalid(message)
        } catch {
            return .network(error.localizedDescription)
        }
    }
}

// MARK: - Gemini scene generation

struct GenerationRequest {
    var prompt: String
    var script: String?
    var voiceoverSeconds: Double?
    var style: StyleProfile
    var aspect: AspectRatio
    var assets: [(handle: String, kind: String, detail: String)]
}

extension GeminiClient {
    static let model = "gemini-flash-latest"

    enum GenerationError: LocalizedError {
        case http(Int, String)
        case empty(String)
        case badJSON(String)
        var errorDescription: String? {
            switch self {
            case .http(429, _): return "Gemini's free limit was reached. Wait for the daily reset, or try again in a minute."
            case .http(let code, let msg): return "Gemini returned an error (\(code)): \(msg)"
            case .empty(let reason): return "Gemini returned no scene (\(reason)). Try rewording the prompt."
            case .badJSON(let detail): return "Gemini's scene file couldn't be read: \(detail)"
            }
        }
    }

    static func systemInstruction(_ r: GenerationRequest) -> String {
        let (w, h) = r.aspect.size
        let palette = r.style.palette.map { String(format: "#%06X", $0) }.joined(separator: ", ")
        return """
        You are North Visuals, a senior motion designer. You design short motion graphics videos as a JSON scene file.
        Output ONLY one JSON object with this exact shape:
        {"title": string, "duration": number (seconds), "background": "#RRGGBB", "accent": "#RRGGBB", "textColor": "#RRGGBB",
         "fontFamily": "sans" | "serif" | "condensed" | "rounded",
         "layers": [ {"id": short-kebab-id, "kind": "text" | "caption" | "shape" | "asset",
           "text": string (text/caption only), "asset": "@handle" (asset only),
           "start": seconds, "duration": seconds,
           "x": 0..1 centre across, "y": 0..1 centre down, "width": 0..1 of frame width, "height": 0..1 of frame height (shapes only),
           "size": font size as a fraction of frame height (0.03 small to 0.14 huge), "weight": 400..900,
           "color": "#RRGGBB", "shape": "rect" | "circle" | "line",
           "animIn": "fadeUp" | "popIn" | "slideLeft" | "slideRight" | "scaleIn" | "spinIn" | "blurIn" | "wipe" | "typeOn" | "kinetic" | "none",
           "animOut": "fade" | "slideUp" | "scaleOut" | "none",
           "emphasis": "none" | "pulse" | "float" | "shake",
           "track": integer, higher draws on top } ] }
        Rules:
        - Frame is \(w)x\(h) (\(r.aspect.rawValue)). Keep everything inside the safe area: x 0.08..0.92, y 0.08..0.92. Captions sit near y 0.82.
        - Short punchy text: at most 6 words per text layer. Never overlap two text layers at the same place and time.
        - Pacing: about \(r.style.cutsPerMinute) visual changes per minute. Change what is on screen at that rhythm.
        - Style "\(r.style.name)" (\(r.style.tags)). Palette: \(palette). Typography: \(r.style.typography). Prefer motion: \(r.style.motion.joined(separator: ", ")).
        - Use shapes (bars, circles, lines) as graphic accents behind or beside text, with lower track numbers.
        - Use the user's assets by their @handle exactly. If the prompt says when an asset appears, use that time.
        - Every layer must end by the video duration. Use 8 to 30 layers.
        """
    }

    static func userMessage(_ r: GenerationRequest) -> String {
        var parts = ["Brief: \(r.prompt)"]
        if let seconds = r.voiceoverSeconds {
            parts.append("Voiceover length: \(String(format: "%.1f", seconds)) seconds. The video duration must equal this.")
        } else {
            parts.append("No voiceover. Choose a duration between 8 and 30 seconds (15 if unsure).")
        }
        if let script = r.script, !script.isEmpty {
            parts.append("Script (spread its key phrases across the timeline in order, as captions or titles):\n" + String(script.prefix(6000)))
        }
        if r.assets.isEmpty {
            parts.append("No assets were provided.")
        } else {
            parts.append("Assets:\n" + r.assets.map { "- \($0.handle) (\($0.kind)) \($0.detail)" }.joined(separator: "\n"))
        }
        return parts.joined(separator: "\n\n")
    }

    static func generateScenes(key: String, request r: GenerationRequest) async throws -> SceneDoc {
        let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent")!
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue(key, forHTTPHeaderField: "x-goog-api-key")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.timeoutInterval = 180
        let body: [String: Any] = [
            "systemInstruction": ["parts": [["text": systemInstruction(r)]]],
            "contents": [["role": "user", "parts": [["text": userMessage(r)]]]],
            "generationConfig": ["responseMimeType": "application/json", "temperature": 0.9]
        ]
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: req)
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        guard code == 200 else {
            let msg = (json?["error"] as? [String: Any])?["message"] as? String ?? String(decoding: data.prefix(300), as: UTF8.self)
            throw GenerationError.http(code, msg)
        }
        guard let candidate = (json?["candidates"] as? [[String: Any]])?.first else {
            let reason = (json?["promptFeedback"] as? [String: Any])?["blockReason"] as? String ?? "no candidates"
            throw GenerationError.empty(reason)
        }
        let text = ((candidate["content"] as? [String: Any])?["parts"] as? [[String: Any]])?
            .compactMap { $0["text"] as? String }.joined() ?? ""
        guard !text.isEmpty else { throw GenerationError.empty(candidate["finishReason"] as? String ?? "empty") }
        return try decodeScene(text)
    }

    /// Accepts plain JSON or JSON wrapped in a code fence.
    static func decodeScene(_ text: String) throws -> SceneDoc {
        var t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let first = t.firstIndex(of: "{"), let last = t.lastIndex(of: "}") { t = String(t[first...last]) }
        do {
            let doc = try JSONDecoder().decode(SceneDoc.self, from: Data(t.utf8))
            guard !doc.layers.isEmpty else { throw GenerationError.empty("no layers") }
            return doc
        } catch let e as GenerationError {
            throw e
        } catch {
            throw GenerationError.badJSON(error.localizedDescription)
        }
    }
}

// MARK: - Usage (counted locally; Google does not report remaining free quota)

@MainActor
final class UsageTracker: ObservableObject {
    @Published private(set) var used: Int = 0
    @Published var dailyLimit: Int {
        didSet { UserDefaults.standard.set(dailyLimit, forKey: "nv.dailyLimit") }
    }

    private let pacific = TimeZone(identifier: "America/Los_Angeles")!

    init() {
        let saved = UserDefaults.standard.integer(forKey: "nv.dailyLimit")
        dailyLimit = saved > 0 ? saved : 250
        refresh()
    }

    private var pacificDayKey: String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = pacific
        let c = cal.dateComponents([.year, .month, .day], from: Date())
        return "nv.usage.\(c.year!)-\(c.month!)-\(c.day!)"
    }

    func refresh() {
        used = UserDefaults.standard.integer(forKey: pacificDayKey)
    }

    func record(_ requests: Int = 1) {
        refresh()
        used += requests
        UserDefaults.standard.set(used, forKey: pacificDayKey)
    }

    var fraction: Double { dailyLimit > 0 ? min(1, Double(used) / Double(dailyLimit)) : 0 }

    /// Next midnight Pacific time, shown in the Mac's own time zone (handles daylight saving).
    var resetText: String {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = pacific
        let startOfToday = cal.startOfDay(for: Date())
        let next = cal.date(byAdding: .day, value: 1, to: startOfToday) ?? Date()
        let f = DateFormatter()
        f.timeStyle = .short
        f.dateStyle = .none
        return f.string(from: next)
    }
}

// MARK: - Bundled tools

enum BundledTools {
    static let names = ["ffmpeg", "ffprobe"]

    static func url(_ name: String) -> URL? {
        guard let base = Bundle.main.resourceURL else { return nil }
        let url = base.appendingPathComponent("bin").appendingPathComponent(name)
        return FileManager.default.isExecutableFile(atPath: url.path) ? url : nil
    }

    struct RunResult {
        let status: Int32
        let output: String
    }

    static func run(_ executable: URL, _ arguments: [String]) async -> RunResult {
        await Task.detached(priority: .userInitiated) {
            let process = Process()
            process.executableURL = executable
            process.arguments = arguments
            let pipe = Pipe()
            process.standardOutput = pipe
            process.standardError = pipe
            do {
                try process.run()
            } catch {
                return RunResult(status: -1, output: error.localizedDescription)
            }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            return RunResult(status: process.terminationStatus, output: String(decoding: data, as: UTF8.self))
        }.value
    }

    /// First line of `tool -version`, or nil if the tool is missing or broken.
    static func version(_ name: String) async -> String? {
        guard let url = url(name) else { return nil }
        let result = await run(url, ["-version"])
        guard result.status == 0 else { return nil }
        return result.output.split(separator: "\n").first.map(String.init)
    }
}
