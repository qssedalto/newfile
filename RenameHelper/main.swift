import AppKit
import ApplicationServices
import CoreGraphics

private func attr(_ node: AXUIElement, _ name: String) -> CFTypeRef? {
    var value: CFTypeRef?
    return AXUIElementCopyAttributeValue(node, name as CFString, &value) == .success ? value : nil
}
private func element(_ value: CFTypeRef?) -> AXUIElement? {
    guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
    return (value as! AXUIElement)
}
private func children(_ node: AXUIElement, _ key: String) -> [AXUIElement] {
    attr(node, key) as? [AXUIElement] ?? []
}
private let roles: Set<String> = ["AXList", "AXOutline", "AXTable", "AXBrowser", "AXScrollArea", "AXGroup", "AXRow", "AXCell", "AXImage", "AXLayoutArea"]
private func urls(_ node: AXUIElement, _ depth: Int = 0) -> Set<URL> {
    let value = attr(node, "AXURL")
    if let url = value as? URL, url.isFileURL { return [url.standardizedFileURL] }
    if let string = value as? String, let url = URL(string: string), url.isFileURL { return [url.standardizedFileURL] }
    guard depth < 2 else { return [] }
    let items = children(node, "AXChildren")
    guard items.count <= 12 else { return [] }
    return items.reduce(into: Set<URL>()) { $0.formUnion(urls($1, depth + 1)) }
}
private func matches(_ finder: NSRunningApplication, _ target: URL) -> Bool {
    guard NSWorkspace.shared.frontmostApplication?.processIdentifier == finder.processIdentifier else { return false }
    let app = AXUIElementCreateApplication(finder.processIdentifier)
    AXUIElementSetMessagingTimeout(app, 0.10)
    guard let focus = element(attr(app, "AXFocusedUIElement")) else { return false }
    if let window = element(attr(app, "AXFocusedWindow")),
       let subrole = attr(window, "AXSubrole") as? String,
       ["AXDialog", "AXSystemDialog", "AXFloatingWindow"].contains(subrole) { return false }
    var current: AXUIElement? = focus
    for _ in 0..<6 {
        guard let node = current, let role = attr(node, "AXRole") as? String, roles.contains(role) else { break }
        for key in ["AXSelectedRows", "AXSelectedChildren"] {
            let selected = children(node, key)
            guard !selected.isEmpty else { continue }
            guard selected.count == 1 else { return false }
            let paths = urls(selected[0])
            if !paths.isEmpty { return paths == Set([target]) }
        }
        current = element(attr(node, "AXParent"))
    }
    return false
}
private func rename(_ path: String, _ timestamp: Double) {
    guard AXIsProcessTrusted(), path.hasPrefix("/"),
          Date().timeIntervalSince1970 - timestamp >= 0,
          Date().timeIntervalSince1970 - timestamp < 2,
          let finder = NSWorkspace.shared.frontmostApplication,
          finder.bundleIdentifier == "com.apple.finder" else { return }
    let target = URL(fileURLWithPath: path).standardizedFileURL
    let deadline = min(timestamp + 2, Date().timeIntervalSince1970 + 0.7)
    while Date().timeIntervalSince1970 < deadline {
        guard NSWorkspace.shared.frontmostApplication?.processIdentifier == finder.processIdentifier else { return }
        if matches(finder, target) {
            guard matches(finder, target), Date().timeIntervalSince1970 < deadline,
                  NSWorkspace.shared.frontmostApplication?.processIdentifier == finder.processIdentifier,
                  let down = CGEvent(keyboardEventSource: nil, virtualKey: 36, keyDown: true),
                  let up = CGEvent(keyboardEventSource: nil, virtualKey: 36, keyDown: false) else { return }
            down.flags = []
            up.flags = []
            down.postToPid(finder.processIdentifier)
            up.postToPid(finder.processIdentifier)
            return
        }
        Thread.sleep(forTimeInterval: 0.06)
    }
}
// Finder Sync can return nil outside its managed locations. Only query Finder
// when the user explicitly clicks a copy command, never from a menu refresh.
// The Apple event is subject to the normal macOS Automation consent dialog.
private func copyFinderContext(folderOnly: Bool) {
    guard NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" else {
        NSSound.beep()
        return
    }
    let source: String
    if folderOnly {
        source = """
        tell application id "com.apple.finder"
            if (count of Finder windows) is 0 then
                return {}
            end if
            return {POSIX path of ((target of front Finder window) as alias)}
        end tell
        """
    } else {
        source = """
        tell application id "com.apple.finder"
            set paths to {}
            repeat with anItem in (get selection)
                set end of paths to POSIX path of (anItem as alias)
            end repeat
            return paths
        end tell
        """
    }
    var error: NSDictionary?
    guard let script = NSAppleScript(source: source),
          let result = script.executeAndReturnError(&error) as NSAppleEventDescriptor?,
          error == nil else {
        let alert = NSAlert()
        alert.messageText = "无法获取 Finder 地址"
        alert.informativeText = "请在系统设置 → 隐私与安全性 → 自动化中允许 NewFile Rename Helper 控制 Finder，并确认当前窗口是实际文件夹。\n" + (error?[NSAppleScript.errorMessage] as? String ?? "")
        alert.addButton(withTitle: "好")
        NSApplication.shared.activate(ignoringOtherApps: true)
        alert.runModal()
        return
    }
    guard result.numberOfItems > 0 else {
        NSSound.beep()
        return
    }
    let paths = (1...result.numberOfItems).compactMap { result.atIndex($0)?.stringValue }
    guard paths.count == result.numberOfItems, paths.allSatisfy({ $0.hasPrefix("/") }),
          NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" else {
        NSSound.beep()
        return
    }
    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    if !pasteboard.setString(paths.joined(separator: "\n"), forType: .string) { NSSound.beep() }
}

let args = CommandLine.arguments
if args.count == 2 && args[1] == "--request-access" {
    let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
    if !AXIsProcessTrustedWithOptions(options) {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
        RunLoop.current.run(until: Date().addingTimeInterval(1))
    }
} else if args.count == 4 && args[1] == "--rename", let timestamp = Double(args[3]) {
    rename(args[2], timestamp)
} else if args.count == 2 && ["--copy-folder", "--copy-selection"].contains(args[1]) {
    copyFinderContext(folderOnly: args[1] == "--copy-folder")
}
