import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

@MainActor
final class PreferencesViewModel: ObservableObject {
    @Published var fileTypes: [FileTypeEntry]
    @Published var renameAfterCreation: Bool {
        didSet { store?.renameAfterCreation = renameAfterCreation }
    }
    @Published var useRightClickSubmenu: Bool {
        didSet { store?.useRightClickSubmenu = useRightClickSubmenu }
    }

    private let store: SettingsStore?
    private var persistCancellable: AnyCancellable?

    init(store: SettingsStore? = SettingsStore.appGroupStore()) {
        self.store = store
        self.fileTypes = store?.fileTypes ?? SeedPresets.builtIns
        self.useRightClickSubmenu = store?.useRightClickSubmenu ?? false
        self.renameAfterCreation = store?.renameAfterCreation ?? false

        // Persist off a debounce, not per keystroke: every edit used to JSON-encode
        // the full list into UserDefaults synchronously from the row's onChange.
        persistCancellable = $fileTypes
            .dropFirst()
            .debounce(for: .milliseconds(300), scheduler: RunLoop.main)
            .sink { [store] types in
                store?.fileTypes = Self.validOnly(types)
            }
    }

    /// Rows with an invalid extension stay visible in the UI but never reach
    /// the store (the extension would render them in the Finder menu).
    nonisolated private static func validOnly(_ types: [FileTypeEntry]) -> [FileTypeEntry] {
        types.filter { $0.isBuiltIn || (try? FileTypeEntry.validateExtension($0.ext)) != nil }
    }

    func persist() {
        store?.fileTypes = Self.validOnly(fileTypes)
    }

    func delete(_ entry: FileTypeEntry) {
        fileTypes.removeAll { $0.id == entry.id }
        persist()
    }

    func addCustomType() {
        let new = FileTypeEntry(
            ext: "",
            baseName: "",
            displayName: "",  // blank -> menuTitle derives from ext
            template: "",
            enabled: true,
            isBuiltIn: false
        )
        fileTypes.append(new)
    }
}

struct PreferencesView: View {
    /// Owned by PreferencesWindowController for the life of one open window.
    @ObservedObject var vm: PreferencesViewModel
    let onDone: () -> Void
    @State private var draggingID: UUID?
    @State private var configError = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("文件类型").font(.headline)
                Spacer()
                Button("导入配置…") { transferConfig(importing: true) }
                Button("导出配置…") { transferConfig(importing: false) }
                Button("添加类型…") { vm.addCustomType() }
            }

            columnHeaders

            // Plain ScrollView, not List: the NSTableView row machinery behind
            // List added first-click latency on the row text fields.
            ScrollView {
                VStack(spacing: 0) {
                    ForEach($vm.fileTypes) { $entry in
                        if !entry.isBuiltIn && isFirstCustom(entry, in: vm.fileTypes) {
                            sectionHeader("自定类型")
                        }
                        FileTypeRow(
                            entry: $entry,
                            onDelete: entry.isBuiltIn ? nil : { vm.delete(entry) },
                            onReorderDrag: {
                                draggingID = entry.id
                                return NSItemProvider(object: entry.id.uuidString as NSString)
                            }
                        )
                        .padding(.horizontal, 8)
                        .onDrop(of: [.text],
                                delegate: RowReorderDelegate(item: entry,
                                                             list: $vm.fileTypes,
                                                             draggingID: $draggingID))
                    }
                }
                .padding(.vertical, 8)
            }
            .frame(minHeight: 320, maxHeight: .infinity)
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color(nsColor: .separatorColor), lineWidth: 1)
            )

            Toggle("在子菜单中显示已启用的文件类型", isOn: $vm.useRightClickSubmenu)
            Text("关闭后，各文件类型直接显示在 Finder 菜单中。")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Toggle("创建后立即重命名", isOn: $vm.renameAfterCreation)
                Spacer()
                Button("设置辅助功能权限…") {
                    RenameHelperLauncher.requestPermission(hostApp: Bundle.main.bundleURL)
                }
            }
            Text("需要授权 NewFile Rename Helper。无法确认 Finder 选中项时，请手动按 Return。")
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack {
                Spacer()
                Button("完成") {
                    vm.persist()
                    onDone()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(minWidth: 660, minHeight: 620)
        .background(InitialFocusClearer())
        .alert("无法导入或导出配置", isPresented: $configError) {
            Button("好", role: .cancel) {}
        }
    }

    private struct Config: Codable {
        var fileTypes: [FileTypeEntry]
        var useRightClickSubmenu: Bool
    }

    private func transferConfig(importing: Bool) {
        do {
            if importing {
                let panel = NSOpenPanel()
                panel.allowedContentTypes = [.json]
                guard panel.runModal() == .OK, let url = panel.url else { return }
                let values = try url.resourceValues(forKeys: [.fileSizeKey])
                guard (values.fileSize ?? Int.max) <= 32 * 1024 * 1024 else { throw CocoaError(.fileReadTooLarge) }
                let config = try JSONDecoder().decode(Config.self, from: Data(contentsOf: url))
                guard Set(config.fileTypes.map(\.id)).count == config.fileTypes.count,
                      config.fileTypes.allSatisfy({ (try? FileTypeEntry.validateExtension($0.ext)) == $0.ext && ($0.binaryTemplate == nil || $0.hasBinaryTemplate) && !$0.baseName.contains("/") && !$0.baseName.contains("\\") }) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
                let confirm = NSAlert()
                confirm.messageText = "替换当前配置？"
                confirm.informativeText = "建议先导出备份。"
                confirm.addButton(withTitle: "替换")
                confirm.addButton(withTitle: "取消")
                guard confirm.runModal() == .alertFirstButtonReturn else { return }
                vm.fileTypes = config.fileTypes
                vm.useRightClickSubmenu = config.useRightClickSubmenu
                vm.persist()
            } else {
                let panel = NSSavePanel()
                panel.allowedContentTypes = [.json]
                panel.nameFieldStringValue = "NewFile.json"
                guard panel.runModal() == .OK, let url = panel.url else { return }
                let config = Config(fileTypes: vm.fileTypes, useRightClickSubmenu: vm.useRightClickSubmenu)
                try JSONEncoder().encode(config).write(to: url, options: .atomic)
            }
        } catch { configError = true }
    }

    /// Column captions for the row fields. Mirrors FileTypeRow's fixed widths
    /// so the captions line up; "enabled" spans the handle + toggle columns.
    private var columnHeaders: some View {
        HStack(spacing: 8) {
            Text("启用")
                .frame(width: FileTypeRow.handleColumnWidth + 8 + FileTypeRow.toggleColumnWidth,
                       alignment: .trailing)
                .help("勾选的类型显示在 Finder 菜单中")
            Text("扩展名")
                .frame(width: 110, alignment: .leading)
            Text("菜单名称")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("默认文件名")
                .frame(maxWidth: .infinity, alignment: .leading)
            Text("模板")
                .frame(width: FileTypeRow.templateColumnWidth)
            Color.clear.frame(width: FileTypeRow.deleteColumnWidth + 4, height: 1)
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 8)
        .padding(.bottom, -6)
    }

    private func isFirstCustom(_ entry: FileTypeEntry, in list: [FileTypeEntry]) -> Bool {
        guard let first = list.first(where: { !$0.isBuiltIn }) else { return false }
        return first.id == entry.id
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 14)
            .padding(.bottom, 2)
            .padding(.horizontal, 8)
    }
}

/// Moves the dragged row as the cursor passes over other rows; the drop
/// itself just clears the drag state.
private struct RowReorderDelegate: DropDelegate {
    let item: FileTypeEntry
    @Binding var list: [FileTypeEntry]
    @Binding var draggingID: UUID?

    func dropEntered(info: DropInfo) {
        guard let draggingID, draggingID != item.id,
              let from = list.firstIndex(where: { $0.id == draggingID }),
              let to = list.firstIndex(where: { $0.id == item.id })
        else { return }
        withAnimation {
            list.move(fromOffsets: IndexSet(integer: from),
                      toOffset: to > from ? to + 1 : to)
        }
    }

    func dropUpdated(info: DropInfo) -> DropProposal? {
        DropProposal(operation: .move)
    }

    func performDrop(info: DropInfo) -> Bool {
        draggingID = nil
        return true
    }
}

#Preview {
    PreferencesView(vm: PreferencesViewModel(store: nil), onDone: {})
}

/// Opens Settings with no text field focused. When the window is shown, its
/// first text field (the .txt menu label) became first responder with all its
/// text selected, so the next keystroke replaced it. This clears that when the
/// view lands in its window. The window is created fresh on every open
/// (PreferencesWindowController), so this runs once per open; bringing an
/// already open window forward leaves the user's focus alone. Clicking or
/// tabbing into a field works as before.
private struct InitialFocusClearer: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { ClearerView() }
    func updateNSView(_ nsView: NSView, context: Context) {}

    private final class ClearerView: NSView {
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            DispatchQueue.main.async { [weak window] in
                guard let window, window.firstResponder is NSText else { return }
                window.makeFirstResponder(nil)
            }
        }
    }
}
