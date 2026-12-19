import Foundation

enum APIKey {
    enum Error: Swift.Error {
        case fileNotFound, empty
    }

    /// Each build configuration uses exactly one key file, with no fallback between them: a Release
    /// build must never quietly ship the dev key. `scripts/check-release-api-key.sh` enforces this at build time.
    static func load(from bundle: Bundle = .main) throws -> String {
        let name = bundle.object(forInfoDictionaryKey: "APIKeyFileName") as? String
            ?? (ProcessInfo.processInfo.environment["CYCLESTREETS_ENV"] == "live"
                ? "APIKey_live" : "APIKey_dev")
        return try loadKey(named: name, in: bundle)
    }

    private static func loadKey(named name: String, in bundle: Bundle) throws -> String {
        guard let url = bundle.url(forResource: name, withExtension: "txt") else {
            throw Error.fileNotFound
        }
        let key = (try String(contentsOf: url, encoding: .utf8))
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else { throw Error.empty }
        return key
    }
}
