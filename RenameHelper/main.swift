import AppKit
import ApplicationServices
import CoreGraphics
import Carbon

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
private func showCopyError(_ message: String) {
    NSLog("NewFile folder copy: %@", message)
    let alert = NSAlert()
    alert.messageText = "无法拷贝 Finder 地址"
    alert.informativeText = message
    alert.addButton(withTitle: "好")
    NSApplication.shared.activate(ignoringOtherApps: true)
    alert.runModal()
}

private func copyPaths(_ paths: [String], format: PathCopy.Format = .address, context: PathCopy.Context = .selection) {
    guard !paths.isEmpty, paths.allSatisfy({ $0.hasPrefix("/") }) else {
        showCopyError("当前 Finder 位置没有可拷贝的文件系统地址。")
        return
    }
    let pasteboard = NSPasteboard.general
    pasteboard.clearContents()
    if !pasteboard.setString(PathCopy.text(for: paths.map { URL(fileURLWithPath: $0) }, format: format, context: context), forType: .string) {
        showCopyError("写入系统剪贴板失败。")
    }
}

private func currentFolderFromAX(_ finder: NSRunningApplication) -> String? {
    guard AXIsProcessTrusted() else { return nil }
    let app = AXUIElementCreateApplication(finder.processIdentifier)
    AXUIElementSetMessagingTimeout(app, 0.25)
    guard let window = element(attr(app, "AXFocusedWindow")) else { return nil }
    let value = attr(window, "AXDocument")
    let url = (value as? URL) ?? (value as? String).flatMap { URL(string: $0) }
    guard let url, url.isFileURL else { return nil }
    var directory: ObjCBool = false
    guard FileManager.default.fileExists(atPath: url.path, isDirectory: &directory), directory.boolValue else { return nil }
    return url.path
}

private func copyFinderContext(folderOnly: Bool, requestedAt: Double, automatic: Bool = false, format: PathCopy.Format = .address) {
    let age = Date().timeIntervalSince1970 - requestedAt
    guard age >= 0, age < 10 else { return }
    guard let finder = NSRunningApplication.runningApplications(withBundleIdentifier: "com.apple.finder").first else {
        showCopyError("Finder 未运行。")
        return
    }
    // Launch Services or a permission sheet can briefly make our helper
    // frontmost. Accept only Finder or our own agent before reading context.
    let front = NSWorkspace.shared.frontmostApplication
    guard front?.processIdentifier == finder.processIdentifier ||
          front?.processIdentifier == ProcessInfo.processInfo.processIdentifier else {
        showCopyError("请保持 Finder 窗口在前台，然后重新选择拷贝地址。")
        return
    }
    if folderOnly && !automatic, let path = currentFolderFromAX(finder) {
        copyPaths([path], format: format, context: .currentFolder)
        return
    }
    let source: String
    if automatic {
        source = """
        tell application id "com.apple.finder"
            set picked to get selection
            set paths to {"selection"}
            if (count of picked) > 0 then
                repeat with anItem in picked
                    try
                        set end of paths to URL of anItem
                    on error
                        set end of paths to POSIX path of (anItem as alias)
                    end try
                end repeat
                return paths
            end if
            if (count of Finder windows) is 0 then return {}
            set folderTarget to target of front Finder window
            try
                return {"currentFolder", URL of folderTarget}
            on error
                return {"currentFolder", POSIX path of (folderTarget as alias)}
            end try
        end tell
        """
    } else if folderOnly {
        source = """
        tell application id "com.apple.finder"
            if (count of Finder windows) is 0 then return {}
            set folderTarget to target of front Finder window
            try
                return {URL of folderTarget}
            on error
                return {POSIX path of (folderTarget as alias)}
            end try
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
    guard let script = NSAppleScript(source: source) else {
        showCopyError("无法初始化 Finder 查询。")
        return
    }
    let result = script.executeAndReturnError(&error)
    if let error {
        showCopyError("请在系统设置 → 隐私与安全性 → 自动化中允许 NewFile Rename Helper 控制 Finder。\n\n" + (error[NSAppleScript.errorMessage] as? String ?? String(describing: error)))
        return
    }
    guard result.numberOfItems > 0 else {
        showCopyError("当前没有可读取的 Finder 文件夹或选中项目。")
        return
    }
    // The automatic query carries an explicit context marker. Do not
    // infer selection vs current directory from whether a URL is a folder.
    var context: PathCopy.Context = folderOnly ? .currentFolder : .selection
    var firstPathIndex = 1
    if automatic {
        switch result.atIndex(1)?.stringValue {
        case "selection": context = .selection
        case "currentFolder": context = .currentFolder
        default:
            showCopyError("Finder 返回了无法识别的选择状态。")
            return
        }
        firstPathIndex = 2
    }
    guard result.numberOfItems >= firstPathIndex else {
        showCopyError("当前没有可读取的 Finder 地址。")
        return
    }
    let paths = (firstPathIndex...result.numberOfItems).compactMap { index -> String? in
        guard let value = result.atIndex(index)?.stringValue else { return nil }
        if value.hasPrefix("/") { return value }
        guard let url = URL(string: value), url.isFileURL else { return nil }
        return url.path
    }
    guard paths.count == result.numberOfItems - firstPathIndex + 1 else {
        showCopyError("当前 Finder 位置不是实际文件系统目录。")
        return
    }
    // Automation consent may bring System Settings to the foreground.
    // Require a fresh click if the original Finder context is no longer active.
    let current = NSWorkspace.shared.frontmostApplication
    guard current?.processIdentifier == finder.processIdentifier ||
          current?.processIdentifier == ProcessInfo.processInfo.processIdentifier else {
        showCopyError("Finder 焦点已改变。请返回原窗口，再点击一次拷贝地址。")
        return
    }
    copyPaths(paths, format: format, context: context)
}

// Read only the live Finder context, with existing Automation authorization.
 // No prompts, clipboard writes, or long-lived monitoring during menu creation.
private func probeContext(token: String, requestedAt: Double) {
    let age = Date().timeIntervalSince1970 - requestedAt
    guard age >= 0, age < 1,
          let directory = FinderContextProbe.directory(for: token),
          FileManager.default.fileExists(atPath: directory.path),
          NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder" else { return }
    let target = NSAppleEventDescriptor(bundleIdentifier: "com.apple.finder")
    guard AEDeterminePermissionToAutomateTarget(target.aeDesc, typeWildCard, typeWildCard, false) == noErr else { return }
    let source = """
    with timeout of 1 second
        tell application id "com.apple.finder"
            set picked to get selection
            if (count of picked) > 0 then
                set paths to {"selection"}
                repeat with anItem in picked
                    set end of paths to URL of anItem
                end repeat
                return paths
            end if
            if (count of Finder windows) is 0 then return {}
            return {"currentFolder", URL of (target of front Finder window)}
        end tell
    end timeout
    """
    var error: NSDictionary?
    guard FileManager.default.fileExists(atPath: directory.path),
          let script = NSAppleScript(source: source) else { return }
    let result = script.executeAndReturnError(&error)
    guard error == nil, result.numberOfItems >= 2,
          let marker = result.atIndex(1)?.stringValue,
          let kind = FinderContextProbe.Response.Kind(rawValue: marker),
          NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.apple.finder",
          FileManager.default.fileExists(atPath: directory.path) else { return }
    let paths = (2...result.numberOfItems).compactMap { index -> String? in
        guard let string = result.atIndex(index)?.stringValue,
              let url = URL(string: string), url.isFileURL else { return nil }
        return url.path
    }
    let response = FinderContextProbe.Response(kind: kind, paths: paths)
    guard paths.count == result.numberOfItems - 1, response.valid,
          let data = try? JSONEncoder().encode(response) else { return }
    try? data.write(to: FinderContextProbe.responseURL(in: directory), options: .atomic)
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
} else if args.count == 3 && ["--copy-folder", "--copy-selection"].contains(args[1]), let timestamp = Double(args[2]) {
    copyFinderContext(folderOnly: args[1] == "--copy-folder", requestedAt: timestamp)
} else if args.count == 4 && args[1] == "--copy-context",
          let timestamp = Double(args[2]), let raw = Int(args[3]),
          let format = PathCopy.Format(rawValue: raw) {
    copyFinderContext(folderOnly: false, requestedAt: timestamp, automatic: true, format: format)
} else if args.count == 4 && args[1] == "--probe-context", let timestamp = Double(args[3]) {
    probeContext(token: args[2], requestedAt: timestamp)
}
