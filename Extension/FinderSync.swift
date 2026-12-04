import Cocoa
import FinderSync
import UniformTypeIdentifiers
import os

private let log = Logger(subsystem: "dev.newfile.NewFile", category: "extension")

final class FinderSync: FIFinderSync {

    private let settings: SettingsStore? = SettingsStore.appGroupStore()

    // Snapshot of entries indexed by NSMenuItem.tag at menu-construction time.
    // representedObject can't carry a Swift struct across the FinderSync XPC bridge,
    // so the action handler looks the entry up by tag instead.
    private var menuEntrySnapshot: [FileTypeEntry] = []
    private var pathCopySnapshot: [URL] = []
    private var folderCopySnapshot: URL?
    // Separate tags avoid confusing folder and selection actions.
    private let currentFolderTag = 100
    private let automaticCopyTag = 200

    override init() {
        super.init()
        // Explicit roots help Finder recognize user and cloud locations
        // even when it does not treat the filesystem root as a match.
        var roots: Set<URL> = [URL(fileURLWithPath: "/", isDirectory: true),
                               URL(fileURLWithPath: "/Volumes", isDirectory: true)]
        if let home = FileManager.default.homeDirectory(forUser: NSUserName()) {
            roots.insert(home)
            for relative in ["Desktop", "Documents", "Downloads", "Library/Mobile Documents/com~apple~CloudDocs"] {
                roots.insert(home.appendingPathComponent(relative, isDirectory: true))
            }
        }
        if let volumes = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: nil, options: [.skipHiddenVolumes]) {
            roots.formUnion(volumes)
        }
        FIFinderSyncController.default().directoryURLs = roots
        log.info("FinderSync init")
    }

    // MARK: - Toolbar item

    override var toolbarItemName: String { "NewFile" }

    override var toolbarItemToolTip: String { "新建文件或拷贝项目地址" }

    override var toolbarItemImage: NSImage {
        Self.toolbarIcon(accessibility: "New File")
    }

    // MARK: - Menus

    override func menu(for menu: FIMenuKind) -> NSMenu? {
        switch menu {
        case .contextualMenuForItems:
            let menu = NSMenu(title: "")
            let controller = FIFinderSyncController.default()
            let selected = controller.selectedItemURLs() ?? []
            let urls = selected.isEmpty ? (controller.targetedURL().map { [$0] } ?? []) : selected
            appendPathCopyRows(to: menu, urls: urls)
            return menu.items.isEmpty ? nil : menu
        case .toolbarItemMenu:
            let start = ProcessInfo.processInfo.systemUptime
            let result = buildToolbarMenu()
            let duration = (ProcessInfo.processInfo.systemUptime - start) * 1000
            log.info("Toolbar menu generated in \(duration, privacy: .public) ms")
            return result
        case .contextualMenuForContainer:
            return buildContextMenu()
        case .contextualMenuForSidebar:
            let menu = NSMenu(title: "")
            let controller = FIFinderSyncController.default()
            let urls = controller.targetedURL().map { [$0] } ?? []
            appendPathCopyRows(to: menu, urls: urls)
            return menu.items.isEmpty ? nil : menu
        @unknown default:
            return nil
        }
    }

    private func buildToolbarMenu() -> NSMenu {
        let menu = NSMenu(title: "")
        menuEntrySnapshot = []
        let entries = settings?.enabledTypes ?? []
        if entries.isEmpty {
            appendEmptyRow(to: menu)
        } else {
            addGroupedRows(entries, to: menu)
        }
        let controller = FIFinderSyncController.default()
        let rawSelection = controller.selectedItemURLs()
        let selected = (rawSelection ?? []).filter(\.isFileURL)
        if !selected.isEmpty {
            folderCopySnapshot = nil
            appendPathCopyRows(to: menu, urls: selected)
        } else if rawSelection?.isEmpty == true, let folder = verifiedFolder(controller.targetedURL()) {
            pathCopySnapshot = []
            appendCurrentFolderRow(to: menu, knownFolder: folder)
        } else if let host = hostAppURL(),
                  let context = RenameHelperLauncher.probeContext(hostApp: host) {
            // A fresh response for this menu invocation, never a saved selection.
            if context.kind == .selection {
                folderCopySnapshot = nil
                appendPathCopyRows(to: menu, urls: context.urls)
            } else {
                pathCopySnapshot = []
                appendCurrentFolderRow(to: menu, knownFolder: context.urls.first)
            }
        } else {
            pathCopySnapshot = []
            folderCopySnapshot = nil
            appendAutomaticCopyRows(to: menu)
        }
        menu.addItem(NSMenuItem.separator())
        appendCustomizeRow(to: menu)
        return menu
    }

    private func buildContextMenu() -> NSMenu {
        let menu = NSMenu(title: "")
        menuEntrySnapshot = []
        let entries = settings?.enabledTypes ?? []
        if entries.isEmpty {
            appendEmptyRow(to: menu)
        } else if settings?.useRightClickSubmenu == true {
            let parent = NSMenuItem(title: "新建文件", action: nil, keyEquivalent: "")
            parent.image = Self.menuIcon()
            let sub = NSMenu(title: "")
            addGroupedRows(entries, to: sub)
            parent.submenu = sub
            menu.addItem(parent)
        } else {
            addGroupedRows(entries, to: menu)
        }
        let folder = verifiedFolder(FIFinderSyncController.default().targetedURL())
        appendCurrentFolderRow(to: menu, knownFolder: folder)
        return menu
    }

    private func verifiedFolder(_ url: URL?) -> URL? {
        guard let url, url.isFileURL else { return nil }
        if let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey]),
           let isDirectory = values.isDirectory {
            return isDirectory && values.isPackage != true ? url : nil
        }
        // A directory URL supplied by Finder already carries a directory hint.
        // Metadata may be unavailable for cloud placeholders or scoped URLs.
        if url.hasDirectoryPath,
           !(UTType(filenameExtension: url.pathExtension)?.conforms(to: .package) ?? false) {
            return url
        }
        return nil
    }

    private func appendCurrentFolderRow(to menu: NSMenu, knownFolder: URL?) {
        folderCopySnapshot = knownFolder
        if !menu.items.isEmpty && menu.items.last?.isSeparatorItem != true { menu.addItem(.separator()) }
        let item = NSMenuItem(title: "拷贝当前文件夹地址", action: #selector(copyCurrentFolder(_:)), keyEquivalent: "")
        item.target = self
        item.tag = currentFolderTag
        item.image = Self.templateMenuSymbol("folder")
        menu.addItem(item)
    }

    @objc private func copyCurrentFolder(_ sender: AnyObject?) {
        let controller = FIFinderSyncController.default()
        let selection = controller.selectedItemURLs() ?? []
        let current = selection.isEmpty ? verifiedFolder(controller.targetedURL()) : nil
        if let folder = current ?? folderCopySnapshot {
            writeClipboard(folder.path)
        } else if let host = hostAppURL() {
            RenameHelperLauncher.copyFinderContext(hostApp: host, folderOnly: true)
        } else { NSSound.beep() }
    }

    private func appendAutomaticCopyRows(to menu: NSMenu) {
        if !menu.items.isEmpty { menu.addItem(.separator()) }
        let item = NSMenuItem(title: "拷贝当前地址", action: #selector(copyAutomaticContext(_:)), keyEquivalent: "")
        item.target = self
        item.tag = automaticCopyTag + PathCopy.Format.address.rawValue
        item.image = Self.templateMenuSymbol("link")
        item.toolTip = "优先拷贝所选项目；未选择项目时拷贝当前文件夹。"
        menu.addItem(item)
        let formats = NSMenuItem(title: "其他拷贝格式", action: nil, keyEquivalent: "")
        formats.image = Self.templateMenuSymbol("doc.on.doc")
        let submenu = NSMenu(title: "")
        for format in PathCopy.Format.allCases where format != .address {
            let row = NSMenuItem(title: format.menuTitle, action: #selector(copyAutomaticContext(_:)), keyEquivalent: "")
            row.target = self
            row.tag = automaticCopyTag + format.rawValue
            submenu.addItem(row)
        }
        formats.submenu = submenu
        menu.addItem(formats)
    }

    @objc private func copyAutomaticContext(_ sender: AnyObject?) {
        guard let item = sender as? NSMenuItem,
              let format = PathCopy.Format(rawValue: item.tag - automaticCopyTag) else { return }
        let controller = FIFinderSyncController.default()
        let rawSelection = controller.selectedItemURLs()
        let selected = (rawSelection ?? []).filter(\.isFileURL)
        if !selected.isEmpty {
            writeClipboard(PathCopy.text(for: selected, format: format))
        } else if rawSelection?.isEmpty == true, let folder = verifiedFolder(controller.targetedURL()) {
            writeClipboard(PathCopy.text(for: [folder], format: format, context: .currentFolder))
        } else if let host = hostAppURL() {
            RenameHelperLauncher.copyAutomaticContext(hostApp: host, format: format)
        } else { NSSound.beep() }
    }

    private func appendPathCopyRows(to menu: NSMenu, urls: [URL]) {
        pathCopySnapshot = urls.filter(\.isFileURL)
        guard !pathCopySnapshot.isEmpty else { return }
        if !menu.items.isEmpty { menu.addItem(.separator()) }

        let title = PathCopy.title(for: pathCopySnapshot.map { typeName(for: $0) })
        let direct = NSMenuItem(title: title, action: #selector(copyPath(_:)), keyEquivalent: "")
        direct.target = self
        direct.tag = PathCopy.Format.address.rawValue
        direct.image = Self.templateMenuSymbol("link")
        menu.addItem(direct)

        let formats = NSMenuItem(title: "其他拷贝格式", action: nil, keyEquivalent: "")
        formats.image = Self.templateMenuSymbol("doc.on.doc")
        let submenu = NSMenu(title: "")
        for format in PathCopy.Format.allCases where format != .address {
            let item = NSMenuItem(title: format.menuTitle, action: #selector(copyPath(_:)), keyEquivalent: "")
            item.target = self
            item.tag = format.rawValue
            submenu.addItem(item)
        }
        formats.submenu = submenu
        menu.addItem(formats)
    }

    private func typeName(for url: URL) -> String {
        let values = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
        if values?.isDirectory == true && values?.isPackage != true {
            if let type = UTType(filenameExtension: url.pathExtension), type.conforms(to: .package) {
                // Finder packages (including apps) are documents, not ordinary folders.
            } else { return "文件夹" }
        }
        if let known = PathCopy.knownType(filename: url.lastPathComponent, extension: url.pathExtension) {
            return known
        }
        if values?.isDirectory == true && url.pathExtension.isEmpty { return "文件夹" }
        if url.pathExtension.isEmpty { return "文件" }
        return "\(url.pathExtension.uppercased()) 文件"
    }

    @objc private func copyPath(_ sender: AnyObject?) {
        guard let item = sender as? NSMenuItem else { return }
        guard let format = PathCopy.Format(rawValue: item.tag),
              !pathCopySnapshot.isEmpty else { return }
        writeClipboard(PathCopy.text(for: pathCopySnapshot, format: format))
    }

    private func writeClipboard(_ value: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        if !pasteboard.setString(value, forType: .string) { NSSound.beep() }
    }

    private func appendCustomizeRow(to menu: NSMenu) {
        let item = NSMenuItem(
            title: "自定文件类型…",
            action: #selector(openPreferences(_:)),
            keyEquivalent: ""
        )
        item.target = self
        menu.addItem(item)
    }

    private func appendEmptyRow(to menu: NSMenu) {
        let item = NSMenuItem(
            title: "在 NewFile 中启用文件类型…",
            action: #selector(openPreferences(_:)),
            keyEquivalent: ""
        )
        item.target = self
        menu.addItem(item)
    }

    @objc func openPreferences(_ sender: AnyObject?) {
        log.info("openPreferences requested")
        // Latch the launch-intent BEFORE posting the notification + opening
        // the host. If the app is already running, the observer fires and
        // clears the latch immediately. If the app needs to launch, the
        // notification beats the observer's registration; the AppDelegate
        // checks-and-clears the latch on launch as a fallback.
        settings?.pendingOpenPreferences = true
        DistributedNotificationCenter.default().postNotificationName(
            NewFileNotification.openPreferences,
            object: nil, userInfo: nil, deliverImmediately: true
        )
        if let url = hostAppURL() {
            NSWorkspace.shared.open(url)
        }
    }

    private func hostAppURL() -> URL? {
        // Extension bundle is .../NewFile.app/Contents/PlugIns/NewFileExtension.appex.
        // Walk up four levels to land on the host app.
        let bundle = Bundle(for: FinderSync.self).bundleURL
        return bundle
            .deletingLastPathComponent()  // PlugIns
            .deletingLastPathComponent()  // Contents
            .deletingLastPathComponent()  // NewFile.app
    }

    private func addGroupedRows(_ entries: [FileTypeEntry], to menu: NSMenu) {
        var previous = false
        for group in 0...4 {
            let rows = entries.filter { $0.group == group }
            guard !rows.isEmpty else { continue }
            if previous { menu.addItem(.separator()) }
            for entry in rows { addRow(for: entry, to: menu) }
            previous = true
        }
    }

    private func addRow(for entry: FileTypeEntry, to menu: NSMenu) {
        let item = NSMenuItem(
            title: entry.menuTitle,
            action: #selector(createFromMenuItem(_:)),
            keyEquivalent: ""
        )
        item.target = self
        if let type = UTType(filenameExtension: entry.ext), let image = NSWorkspace.shared.icon(for: type).copy() as? NSImage {
            image.size = NSSize(width: 16, height: 16)
            item.image = image
        } else { item.image = Self.menuIcon() }
        item.tag = menuEntrySnapshot.count
        menuEntrySnapshot.append(entry)
        menu.addItem(item)
    }

    private static func toolbarIcon(accessibility: String?) -> NSImage {
        guard let base = NSImage(systemSymbolName: "square.and.pencil",
                                 accessibilityDescription: accessibility) else {
            return NSImage(size: NSSize(width: 19, height: 19))
        }
        let configuration = NSImage.SymbolConfiguration(pointSize: 19, weight: .regular)
        let image = (base.withSymbolConfiguration(configuration) ?? base).copy() as? NSImage ?? base
        // Preserve the symbol's proportions while giving Finder an explicit
        // toolbar-sized image instead of its default small SF Symbol size.
        let longest = max(image.size.width, image.size.height)
        if longest > 0 {
            let scale = 19 / longest
            image.size = NSSize(width: image.size.width * scale, height: image.size.height * scale)
        }
        image.isTemplate = true
        return image
    }

    // Monochrome Apple SF Symbols resolved against system appearance.
    // Finder controls highlighting; file-type icons remain in full color.
    private static func templateMenuSymbol(_ name: String) -> NSImage {
        guard let base = NSImage(systemSymbolName: name, accessibilityDescription: nil) else {
            let fallback = NSImage(size: NSSize(width: 16, height: 16))
            fallback.isTemplate = true
            return fallback
        }
        // Finder can rasterize extension menu images in its XPC bridge and
        // lose the template flag. Resolve a monochrome color before crossing it.
        let style = UserDefaults.standard.string(forKey: "AppleInterfaceStyle")
            ?? UserDefaults.standard.persistentDomain(forName: UserDefaults.globalDomain)?["AppleInterfaceStyle"] as? String
        let dark = style == "Dark" || (style == nil && NSApp?.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua)
        let color: NSColor = dark ? .white : .black
        let config = NSImage.SymbolConfiguration(pointSize: 15, weight: .regular)
            .applying(NSImage.SymbolConfiguration(paletteColors: [color]))
        let image = base.withSymbolConfiguration(config) ?? base
        image.isTemplate = false
        return image
    }

    private static func menuIcon() -> NSImage {
        templateMenuSymbol("square.and.pencil")
    }

    // MARK: - Actions

    @objc func createFromMenuItem(_ sender: AnyObject?) {
        guard let item = sender as? NSMenuItem,
              menuEntrySnapshot.indices.contains(item.tag) else {
            log.error("createFromMenuItem: tag \(((sender as? NSMenuItem)?.tag ?? -1)) out of range (snapshot=\(self.menuEntrySnapshot.count))")
            NSSound.beep()
            return
        }
        performCreate(entry: menuEntrySnapshot[item.tag])
    }

    private func performCreate(entry: FileTypeEntry) {
        log.info("create entry=\(entry.menuTitle, privacy: .public) ext=\(entry.ext, privacy: .public)")

        let controller = FIFinderSyncController.default()
        let target = controller.targetedURL()
        let selected = controller.selectedItemURLs()

        guard let directory = directoryForCreation(target: target, selected: selected) else {
            log.error("No target directory available")
            NSSound.beep()
            return
        }

        do {
            let url = try createFile(for: entry, in: directory)
            log.info("created file=\(url.path, privacy: .public)")
            // Posted only after a successful write: the setup window's step 2
            // checkmark reads this as "NewFile has created a file".
            DistributedNotificationCenter.default().postNotificationName(
                NewFileNotification.toolbarOrMenuUsed,
                object: nil, userInfo: nil, deliverImmediately: true
            )
            let selected = revealFile(at: url)
            if selected, settings?.renameAfterCreation == true, let host = hostAppURL() {
                RenameHelperLauncher.rename(url: url, hostApp: host)
            }
        } catch {
            log.error("create failed: \(error.localizedDescription, privacy: .public)")
            NSSound.beep()
        }
    }

    // MARK: - Helpers

    private func createFile(for entry: FileTypeEntry, in directory: URL) throws -> URL {
        let url = FilenameGenerator.uniqueFileURL(
            in: directory, baseName: entry.baseName, ext: entry.ext
        )
        let scoped = directory.startAccessingSecurityScopedResource()
        defer { if scoped { directory.stopAccessingSecurityScopedResource() } }
        let data = try entry.creationData()
        try data.write(to: url, options: [.withoutOverwriting])
        return url
    }

    private func directoryForCreation(target: URL?, selected: [URL]?) -> URL? {
        if let target { return resolvedDirectory(for: target) }
        if let first = selected?.first { return resolvedDirectory(for: first) }
        return nil
    }

    private func resolvedDirectory(for url: URL) -> URL {
        var isDir: ObjCBool = false
        if FileManager.default.fileExists(atPath: url.path, isDirectory: &isDir),
           isDir.boolValue {
            return url
        }
        return url.deletingLastPathComponent()
    }

    private func revealFile(at url: URL) -> Bool {
        NSWorkspace.shared.selectFile(
            url.path,
            inFileViewerRootedAtPath: url.deletingLastPathComponent().path
        )
    }
}
