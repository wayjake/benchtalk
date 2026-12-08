import Foundation

/// Who this app is, as the server sees it. Contract: docs/api/v1/README.md.
nonisolated struct ClientInfo: Sendable, Equatable {
    let version: String
    let build: String
    let apiBase: URL

    /// `BenchTalk-Client: ios/0.1.0 (1)`. Required on every call, from the
    /// very first build: an app that never sent it can't be told to update.
    var header: String {
        build.isEmpty ? "ios/\(version)" : "ios/\(version) (\(build))"
    }

    /// "iOS 0.1.0 (1)", for people.
    var label: String { "iOS \(version)" + (build.isEmpty ? "" : " (\(build))") }

    static let current: ClientInfo = {
        let info = Bundle.main.infoDictionary ?? [:]
        return ClientInfo(
            version: info["CFBundleShortVersionString"] as? String ?? "0.0.0",
            build: info["CFBundleVersion"] as? String ?? "",
            apiBase: apiBase(info: info, environment: ProcessInfo.processInfo.environment)
        )
    }()

    /// Release builds use the base in Info.plist (production). Debug builds can
    /// be pointed at another dev server with BENCHTALK_API_BASE.
    static func apiBase(info: [String: Any], environment: [String: String]) -> URL {
        #if DEBUG
        if let override = environment["BENCHTALK_API_BASE"], let url = URL(string: override), url.scheme != nil {
            return url
        }
        #endif
        if let base = info["BenchTalkAPIBase"] as? String, let url = URL(string: base), url.scheme != nil {
            return url
        }
        return URL(string: "https://benchtalk.app")!
    }
}
