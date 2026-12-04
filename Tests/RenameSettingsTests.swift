import XCTest

final class RenameSettingsTests: XCTestCase {
    func testRenameDefaultsOffAndPersists() throws {
        let name = "test.rename.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: name))
        defer { defaults.removePersistentDomain(forName: name) }
        let store = SettingsStore(defaults: defaults)
        XCTAssertFalse(store.renameAfterCreation)
        store.renameAfterCreation = true
        XCTAssertTrue(SettingsStore(defaults: defaults).renameAfterCreation)
        store.renameAfterCreation = false
        XCTAssertFalse(store.renameAfterCreation)
    }
}
