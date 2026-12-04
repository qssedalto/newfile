import AppKit

enum RenameHelperLauncher {
    private static func helperURL(_ host: URL) -> URL {
        host.appendingPathComponent("Contents/Helpers/NewFileRenameHelper.app")
    }

    private static func launch(_ host: URL, _ arguments: [String], completion: ((Error?) -> Void)? = nil) {
        let helper = helperURL(host)
        guard FileManager.default.fileExists(atPath: helper.path) else {
            completion?(NSError(domain: "NewFileRenameHelper", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "找不到重命名辅助程序：\(helper.path)"
            ]))
            return
        }
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        config.createsNewApplicationInstance = true
        config.arguments = arguments
        NSWorkspace.shared.openApplication(at: helper, configuration: config) { _, error in
            if let error { NSLog("NewFile Rename Helper: %@", error.localizedDescription) }
            completion?(error)
        }
    }

    static func requestPermission(hostApp: URL) {
        // Open the pane directly, even when the helper is already trusted
        // or Launch Services refuses to launch it.
        if let settings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(settings)
        }
        launch(hostApp, ["--request-access"]) { error in
            guard let error else { return }
            DispatchQueue.main.async {
                let alert = NSAlert()
                alert.messageText = "无法启动重命名辅助程序"
                alert.informativeText = error.localizedDescription + "\n\n请尝试在辅助功能设置中手动添加：\n" + helperURL(hostApp).path
                alert.addButton(withTitle: "好")
                alert.runModal()
            }
        }
    }

    static func copyFinderContext(hostApp: URL, folderOnly: Bool) {
        launch(hostApp, [folderOnly ? "--copy-folder" : "--copy-selection", String(Date().timeIntervalSince1970)]) { error in
            if let error {
                NSLog("NewFile folder copy launch failed: %@", error.localizedDescription)
                DispatchQueue.main.async { NSSound.beep() }
            }
        }
    }

    // Use a fresh token per menu request. Bound the synchronous wait; if Finder
    // cannot answer during menu construction, the click-time fallback remains.
    static func probeContext(hostApp: URL) -> FinderContextProbe.Response? {
        let token = UUID().uuidString
        guard let directory = FinderContextProbe.directory(for: token) else { return nil }
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: directory, withIntermediateDirectories: false,
                                   attributes: [.posixPermissions: 0o700])
        } catch { return nil }
        defer { try? fm.removeItem(at: directory) }
        let response = FinderContextProbe.responseURL(in: directory)
        let deadline = ProcessInfo.processInfo.systemUptime + 0.12
        launch(hostApp, ["--probe-context", token, String(Date().timeIntervalSince1970)])
        while ProcessInfo.processInfo.systemUptime < deadline {
            if let data = try? Data(contentsOf: response),
               let result = try? JSONDecoder().decode(FinderContextProbe.Response.self, from: data),
               result.valid {
                return result
            }
            Thread.sleep(forTimeInterval: 0.005)
        }
        return nil
    }

    static func copyAutomaticContext(hostApp: URL, format: PathCopy.Format) {
        launch(hostApp, ["--copy-context", String(Date().timeIntervalSince1970), String(format.rawValue)]) { error in
            if let error {
                NSLog("NewFile context copy launch failed: %@", error.localizedDescription)
                DispatchQueue.main.async { NSSound.beep() }
            }
        }
    }

    static func rename(url: URL, hostApp: URL) {
        launch(hostApp, ["--rename", url.path, String(Date().timeIntervalSince1970)])
    }
}
