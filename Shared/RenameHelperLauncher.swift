import AppKit

enum RenameHelperLauncher {
    private static func launch(_ host: URL, _ arguments: [String]) {
        let helper = host.appendingPathComponent("Contents/Helpers/NewFileRenameHelper.app")
        guard FileManager.default.fileExists(atPath: helper.path) else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        config.createsNewApplicationInstance = true
        config.arguments = arguments
        NSWorkspace.shared.openApplication(at: helper, configuration: config) { _, error in
            if let error { NSLog("NewFile Rename Helper: %@", error.localizedDescription) }
        }
    }
    static func requestPermission(hostApp: URL) { launch(hostApp, ["--request-access"]) }
    static func rename(url: URL, hostApp: URL) {
        launch(hostApp, ["--rename", url.path, String(Date().timeIntervalSince1970)])
    }
}
