import XCTest

final class PathCopyTests: XCTestCase {
    func testTitle() {
        XCTAssertEqual(PathCopy.title(for: ["Swift 源文件"]), "拷贝 Swift 源文件地址")
        XCTAssertEqual(PathCopy.title(for: ["PDF 文稿"]), "拷贝 PDF 文稿地址")
        XCTAssertEqual(PathCopy.title(for: ["文件夹"]), "拷贝文件夹地址")
        XCTAssertEqual(PathCopy.title(for: ["文本剪辑"]), "拷贝文本剪辑地址")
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

    func testContainingFolderForEmptySelection() {
        let folder = URL(fileURLWithPath: "/Users/example/Desktop/icns", isDirectory: true)
        let file = folder.appendingPathComponent("word.icns", isDirectory: false)
        XCTAssertEqual(PathCopy.text(for: [folder], format: .parent, context: .currentFolder), folder.path)
        XCTAssertEqual(PathCopy.text(for: [file], format: .parent, context: .selection), folder.path)
        XCTAssertEqual(PathCopy.text(for: [folder], format: .parent, context: .selection), "/Users/example/Desktop")
        XCTAssertEqual(PathCopy.text(for: [folder], format: .address, context: .currentFolder), folder.path)
        XCTAssertEqual(PathCopy.text(for: [folder], format: .name, context: .currentFolder), "icns")
        for format in [PathCopy.Format.shell, .fileURL, .address, .name] {
            XCTAssertEqual(PathCopy.text(for: [folder], format: format, context: .currentFolder),
                           PathCopy.text(for: [folder], format: format, context: .selection))
        }
    }

    func testIconAndClippingNames() {
        XCTAssertEqual(PathCopy.knownType(filename: "word.icns", extension: "icns"), "Apple 图标文件")
        XCTAssertEqual(PathCopy.knownType(filename: "icon.ico", extension: "ico"), "Windows 图标文件")
        XCTAssertEqual(PathCopy.knownType(filename: "test.textClipping", extension: "textClipping"), "文本剪辑")
        XCTAssertEqual(PathCopy.knownType(filename: "test.exe", extension: "exe"), "Windows 可执行文件")
    }

    func testProbeResponseValidation() {
        XCTAssertTrue(FinderContextProbe.Response(kind: .selection, paths: ["/tmp/a.icns"]).valid)
        XCTAssertFalse(FinderContextProbe.Response(kind: .selection, paths: []).valid)
        XCTAssertFalse(FinderContextProbe.Response(kind: .currentFolder, paths: ["/tmp/a", "/tmp/b"]).valid)
        XCTAssertFalse(FinderContextProbe.Response(kind: .selection, paths: ["relative"]).valid)
    }

    func testKnownType() {
        XCTAssertEqual(PathCopy.knownType(filename: "test.R", extension: "R"), "R 脚本")
        XCTAssertEqual(PathCopy.knownType(filename: ".env.local", extension: "local"), "环境变量文件")
        XCTAssertEqual(PathCopy.knownType(filename: "Xcode.app", extension: "app"), "应用程序")
        XCTAssertNil(PathCopy.knownType(filename: "file.xyzunknown", extension: "xyzunknown"))
    }
}
