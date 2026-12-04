import Foundation

/// One-shot, local App Group exchange. Never retain selection history.
enum FinderContextProbe {
    struct Response: Codable {
        enum Kind: String, Codable { case selection, currentFolder }
        let kind: Kind
        let paths: [String]
        let urls: [URL] {
            paths.map { URL(fileURLWithPath: $0, isDirectory: kind == .currentFolder) }
        }
        var valid: Bool {
            !paths.isEmpty && paths.allSatisfy { $0.hasPrefix("/") && !$0.contains("\0") } &&
            (kind == .selection || paths.count == 1)
        }
    }

    static func directory(for token: String) -> URL? {
        guard UUID(uuidString: token) != nil,
              let group = Bundle.main.object(forInfoDictionaryKey: "NewFileAppGroup") as? String,
              let container = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) else { return nil }
        return container.appendingPathComponent("FinderContext-\(token)", isDirectory: true)
    }

    static func responseURL(in directory: URL) -> URL {
        directory.appendingPathComponent("response.json", isDirectory: false)
    }
}
