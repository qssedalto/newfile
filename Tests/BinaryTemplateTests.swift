import XCTest

final class BinaryTemplateTests: XCTestCase {
    func testMissingDocumentTemplateCannotCreate() throws {
        var entry = FileTypeEntry(ext: "xlsx", baseName: "Blank", displayName: "Excel", enabled: true)
        XCTAssertFalse(entry.canCreate)
        XCTAssertThrowsError(try entry.creationData())
        let data = Data([0x50, 0x4b, 0x03, 0x04, 0xff])
        entry.binaryTemplate = data
        XCTAssertEqual(try entry.creationData(), data)
        let restored = try JSONDecoder().decode(FileTypeEntry.self, from: JSONEncoder().encode(entry))
        XCTAssertEqual(restored, entry)
    }
    func testTextStillWorks() throws {
        let entry = FileTypeEntry(ext: "py", baseName: "script", displayName: "Python", template: "print(1)")
        XCTAssertEqual(try entry.creationData(), Data("print(1)".utf8))
    }
}
