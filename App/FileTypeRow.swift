import SwiftUI
import AppKit

struct FileTypeRow: View {
    @Binding var entry: FileTypeEntry
    let onDelete: (() -> Void)?
    /// Supplied by the container; attaches drag-reorder to the handle only,
    /// so drags inside text fields never start a row move.
    let onReorderDrag: (() -> NSItemProvider)?

    @State private var showTemplateEditor = false
    @State private var importError = false
    @State private var extError: String? = nil
    @FocusState private var extFocused: Bool

    static let handleColumnWidth: CGFloat = 20
    static let toggleColumnWidth: CGFloat = 20
    static let templateColumnWidth: CGFloat = 56
    static let deleteColumnWidth: CGFloat = 24

    var body: some View {
        HStack(spacing: 8) {
            dragHandle
                .frame(width: Self.handleColumnWidth)

            Toggle("", isOn: $entry.enabled)
                .labelsHidden()
                .frame(width: Self.toggleColumnWidth)
                .disabled(!extIsValid || !entry.canCreate)
                .help(extIsValid ? "显示在 Finder 菜单中"
                                 : "请先导入模板或输入有效扩展名")

            extensionField
                .frame(width: 110, alignment: .leading)

            TextField(
                "菜单名称",
                text: $entry.displayName,
                prompt: Text(FileTypeEntry.derivedDisplayName(ext: entry.ext))
            )
            .textFieldStyle(.roundedBorder)
            .frame(maxWidth: .infinity)
            .help("Finder 菜单中显示的名称")

            TextField(
                "文件名",
                text: $entry.baseName,
                prompt: Text(entry.ext.isEmpty ? "文件名" : ".\(entry.ext)")
            )
            .textFieldStyle(.roundedBorder)
            .frame(maxWidth: .infinity)
            .help("新文件的名称。留空将创建点文件。")

            templateButton
                .frame(width: Self.templateColumnWidth)

            deleteColumn
                .padding(.leading, 4)
        }
        .padding(.vertical, 4)
        .sheet(isPresented: $showTemplateEditor) {
            TemplateEditorSheet(extLabel: entry.ext, template: $entry.template)
        }
        .onAppear {
            // A just-added custom row (no extension yet) is ready to type into.
            // Set on the next run-loop turn: set during onAppear, the request
            // was dropped and focus fell to the window's first text field.
            if !entry.isBuiltIn && entry.ext.isEmpty {
                DispatchQueue.main.async { extFocused = true }
            }
        }
    }

    @ViewBuilder
    private var dragHandle: some View {
        let handle = Image(systemName: "line.3.horizontal")
            .foregroundStyle(.tertiary)
            .help("拖移以重新排序")
        if let onReorderDrag {
            handle.onDrag(onReorderDrag)
        } else {
            handle
        }
    }

    private var extIsValid: Bool {
        entry.isBuiltIn || (try? FileTypeEntry.validateExtension(entry.ext)) != nil
    }

    private var templateButton: some View {
        Button(entry.requiresBinaryTemplate ? (entry.hasBinaryTemplate ? "替换…" : "导入…") : (entry.template.isEmpty ? "添加…" : "编辑…")) {
            if entry.requiresBinaryTemplate {
                let panel = NSOpenPanel()
                panel.canChooseDirectories = false
                panel.canChooseFiles = true
                panel.allowsMultipleSelection = false
                panel.message = "请选择对应应用程序创建的空白文档（单个文件，最大 2 MiB）。"
                guard panel.runModal() == .OK, let url = panel.url else { return }
                guard url.pathExtension.caseInsensitiveCompare(entry.ext) == .orderedSame,
                      let values = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
                      values.isRegularFile == true, (values.fileSize ?? Int.max) <= FileTypeEntry.maxTemplateBytes,
                      let data = try? Data(contentsOf: url), FileTypeEntry.isArchiveTemplate(data) else {
                    importError = true
                    return
                }
                entry.binaryTemplate = data
                entry.enabled = true
            } else {
                showTemplateEditor = true
            }
        }
        .alert("无法导入文档模板", isPresented: $importError) {
            Button("好", role: .cancel) {}
        } message: {
            Text("请选择由对应应用程序保存的同格式 ZIP 文档文件，且大小不超过 2 MiB。iWork 请使用单个文件格式。")
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
        .tint((entry.template.isEmpty && !entry.hasBinaryTemplate) ? nil : Color.accentColor)
        .help(entry.requiresBinaryTemplate ? "导入真实的空白文档模板" : "编辑初始内容")
    }

    @ViewBuilder
    private var deleteColumn: some View {
        if let onDelete {
            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .frame(width: Self.deleteColumnWidth)
            .help("删除此自定类型")
        } else {
            // Built-ins can be disabled but not deleted; keep column alignment.
            Color.clear.frame(width: Self.deleteColumnWidth, height: 16)
        }
    }

    @ViewBuilder
    private var extensionField: some View {
        if entry.isBuiltIn {
            HStack(spacing: 1) {
                Text(".").foregroundStyle(.secondary)
                Text(entry.ext)
            }
            .font(.system(.body, design: .monospaced))
            .padding(.leading, 7)
        } else {
            HStack(spacing: 2) {
                Text(".")
                    .foregroundStyle(.secondary)
                    .font(.system(.body, design: .monospaced))
                TextField("ext", text: $entry.ext)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))
                    .focused($extFocused)
                    .onChange(of: entry.ext) { newValue in
                        validateAndNormalize(newValue)
                    }
                    .overlay(
                        RoundedRectangle(cornerRadius: 4)
                            .stroke(extError == nil ? .clear : .red, lineWidth: 1)
                    )
                    .help(extError ?? "File extension (letters, 0-9, . _ -)")
            }
        }
    }

    private func validateAndNormalize(_ value: String) {
        do {
            let normalized = try FileTypeEntry.validateExtension(value)
            if normalized != entry.ext {
                entry.ext = normalized
            }
            extError = nil
        } catch let err as FileTypeEntry.ValidationError {
            extError = errorMessage(err)
        } catch {
            extError = "Invalid extension"
        }
    }

    private func errorMessage(_ err: FileTypeEntry.ValidationError) -> String {
        switch err {
        case .empty: return "Extension cannot be empty"
        case .tooLong: return "Extension too long (max 16 chars)"
        case .badCharacters: return "Allowed: letters, 0-9, . _ -"
        }
    }
}
