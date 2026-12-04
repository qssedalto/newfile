import XCTest

final class PathCopyTests: XCTestCase {
    func testTitle() {
        XCTAssertEqual(PathCopy.title(for: ["Swift 源文件"]), "拷贝「Swift 源文件」地址")
        XCTAssertEqual(PathCopy.title(for: ["文件夹", "PDF 文稿"]), "拷贝 2 个项目的地址")
    }

    func testFormats() {
        let a = URL(fileURLWithPath: "/Volumes/Macintosh SSD/文稿/O'Brien.swift")
        let b = URL(fileURLWithPath: "/Volumes/Macintosh SSD/文稿/未命名.txt")
        XCTAssertEqual(PathCopy.text(for: [a], format: .address), a.path)
        XCTAssertEqual(PathCopy.text(for: [a], format: .shell), "'/Volumes/Macintosh SSD/文稿/O'\\''Brien.swift'")
        XCTAssertEqual(PathCopy.text(for: [a, b], format: .parent), "/Volumes/Macintosh SSD/文稿")
        XCTAssertEqual(PathCopy.text(for: [a,b], format: .name), "O'Brien.swift\n未命名.txt")
        XCTAssertEqual(PathCopy.text(for: [a], format: .fileURL), a.absoluteString)
    }

    func testKnownType() {
        XCTAssertEqual(PathCopy.knownType(filename: "test.R", extension: "R"), "R 脚本")
        XCTAssertEqual(PathCopy.knownType(filename: ".env.local", extension: "local"), "环境变量文件")
        XCTAssertEqual(PathCopy.knownType(filename: "Xcode.app", extension: "app"), "应用程序")
        XCTAssertNil(PathCopy.knownType(filename: "file.xyzunknown", extension: "xyzunknown"))
    }
}
