import XCTest
// Shared/ source files are compiled directly into this test target,
// so types like FileTypeEntry / SettingsStore are accessible without
// @testable import NewFile (test target is standalone & unsigned).

final class SeedPresetsTests: XCTestCase {

    func testSeed_orderMatchesSpec() {
        let exts = SeedPresets.builtIns.map { $0.ext }
        XCTAssertEqual(Array(exts.prefix(19)), ["txt","md","env","json","yml","sh","gitignore","html","rtf","docx","xlsx","pptx","pages","numbers","key","R","py","swift","tex"])
        XCTAssertEqual(Array(exts.dropFirst(19)), SeedPresets.additional.map(\.ext))
        XCTAssertEqual(Set(exts.map { $0.lowercased() }).count, exts.count)
    }

    func testSeed_onlyTxtEnabled() {
        for entry in SeedPresets.builtIns {
            if entry.ext == "txt" {
                XCTAssertTrue(entry.enabled, "txt should be enabled by default")
            } else {
                XCTAssertFalse(entry.enabled, "\(entry.ext) should be disabled by default")
            }
        }
    }

    func testSeed_envAndGitignoreHaveEmptyBaseName() {
        let env = SeedPresets.builtIns.first { $0.ext == "env" }
        let gi = SeedPresets.builtIns.first { $0.ext == "gitignore" }
        XCTAssertEqual(env?.baseName, "")
        XCTAssertEqual(gi?.baseName, "")
    }

    func testSeed_allMarkedBuiltIn() {
        XCTAssertTrue(SeedPresets.builtIns.allSatisfy { $0.isBuiltIn })
    }

    func testSeed_templatesEmptyExceptRTF() {
        XCTAssertTrue(SeedPresets.builtIns.prefix(19).filter { $0.ext != "rtf" }.allSatisfy { $0.template.isEmpty })
        XCTAssertNotNil(SeedPresets.additional.first(where: { $0.ext == "ipynb" }).flatMap { try? JSONSerialization.jsonObject(with: Data($0.template.utf8)) })
    }

    /// An empty .rtf is not a valid RTF document (issue #4) — the preset must
    /// carry the minimal header so TextEdit opens it as rich text.
    func testSeed_rtfHasMinimalRTFTemplateAndBaseName() {
        let rtf = SeedPresets.builtIns.first { $0.ext == "rtf" }
        XCTAssertEqual(rtf?.template, "{\\rtf1}")
        XCTAssertEqual(rtf?.baseName, "空白文稿")
    }

    func testSeed_displayNamesNonEmpty() {
        XCTAssertTrue(SeedPresets.builtIns.allSatisfy { !$0.displayName.isEmpty })
    }
}
