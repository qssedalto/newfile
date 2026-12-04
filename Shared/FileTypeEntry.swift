import Foundation

struct FileTypeEntry: Codable, Identifiable, Equatable, Hashable {
    var id: UUID
    var ext: String
    var baseName: String
    var displayName: String
    var template: String
    var binaryTemplate: Data? = nil
    var enabled: Bool
    var isBuiltIn: Bool

    init(
        id: UUID = UUID(),
        ext: String,
        baseName: String,
        displayName: String,
        template: String = "",
        enabled: Bool = false,
        isBuiltIn: Bool = false
    ) {
        self.id = id
        self.ext = ext
        self.baseName = baseName
        self.displayName = displayName
        self.template = template
        self.enabled = enabled
        self.isBuiltIn = isBuiltIn
    }

    static let documentExtensions: Set<String> = ["docx", "xlsx", "pptx", "pages", "numbers", "key"]
    static let maxTemplateBytes = 2 * 1024 * 1024

    var requiresBinaryTemplate: Bool { Self.documentExtensions.contains(ext.lowercased()) }
    var hasBinaryTemplate: Bool { binaryTemplate.map(Self.isArchiveTemplate) ?? false }
    var canCreate: Bool { !requiresBinaryTemplate || hasBinaryTemplate }
    static func isArchiveTemplate(_ data: Data) -> Bool {
        data.count <= maxTemplateBytes && data.starts(with: [0x50, 0x4b, 0x03, 0x04])
    }
    var group: Int {
        switch ext.lowercased() {
        case "txt", "md", "rtf", "tex", "rmd", "bib", "ipynb", "csv", "tsv": return 0
        case "docx", "xlsx", "pptx": return 1
        case "pages", "numbers", "key": return 2
        case "r", "py", "swift", "sh", "html", "sql", "js", "ts", "jsx", "tsx", "css", "scss", "vue", "svelte", "svg", "c", "cpp", "h", "m", "mm", "java", "kt", "go", "rs", "cs", "rb", "lua", "php", "dart", "jl", "ps1", "applescript", "zsh", "fish": return 3
        default: return 4
        }
    }

    func creationData() throws -> Data {
        if requiresBinaryTemplate {
            guard let data = binaryTemplate, Self.isArchiveTemplate(data) else {
                throw CocoaError(.fileReadCorruptFile)
            }
            return data
        }
        return Data(template.utf8)
    }

    /// Menu label shown in Finder. Falls back to a label derived from the
    /// extension when `displayName` is blank (custom types created before the
    /// label was editable, or deliberately left empty).
    var menuTitle: String {
        let trimmed = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? Self.derivedDisplayName(ext: ext) : trimmed
    }

    /// Default menu label for a type with no explicit displayName.
    static func derivedDisplayName(ext: String) -> String {
        let e = ext.trimmingCharacters(in: .whitespacesAndNewlines)
        return e.isEmpty ? "新建文件" : "新建 .\(e) 文件"
    }

    enum ValidationError: Error, Equatable {
        case empty
        case tooLong
        case badCharacters
    }

    /// Normalizes (trim, drop leading dot) and validates a user-typed extension.
    /// Allowed: `[A-Za-z0-9._-]+`, max 16 characters, non-empty after normalization.
    /// Case is kept as typed: some formats use uppercase by convention
    /// (`.R`, `.Rproj`; issue #7).
    static func validateExtension(_ raw: String) throws -> String {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasPrefix(".") { s.removeFirst() }
        if s.isEmpty { throw ValidationError.empty }
        if s.count > 16 { throw ValidationError.tooLong }
        let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789._-")
        if s.unicodeScalars.contains(where: { !allowed.contains($0) }) {
            throw ValidationError.badCharacters
        }
        return s
    }
}
