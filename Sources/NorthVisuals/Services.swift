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
