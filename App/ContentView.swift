import SwiftUI
import FinderSync

@MainActor
final class SetupStatus: ObservableObject {
    @Published private(set) var extensionEnabled: Bool = false
    @Published private(set) var hasUsedAction: Bool = false

    private let usedKey = "hasUsedAction"
    private let firstUseNotification = NewFileNotification.toolbarOrMenuUsed

    init() {
        hasUsedAction = UserDefaults.standard.bool(forKey: usedKey)
        refresh()
        DistributedNotificationCenter.default().addObserver(
            forName: firstUseNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.markUsed()
            }
        }
    }

    func refresh() {
        extensionEnabled = FIFinderSyncController.isExtensionEnabled
    }

    private func markUsed() {
        if !hasUsedAction {
            hasUsedAction = true
            UserDefaults.standard.set(true, forKey: usedKey)
        }
    }
}

struct ContentView: View {
    @StateObject private var status = SetupStatus()

    private let horizontalPadding: CGFloat = 32

    /// macOS 27 moved the toggle: NewFile is listed under File Providers in the
    /// By Category view, and "Added Extensions" is gone (issue #10). Earlier
    /// versions keep the original path.
    private static var extensionSettingsPath: String {
        if #available(macOS 27, *) {
            return "系统设置 → 通用 → 登录项与扩展 → 扩展 → 按类别 → 文件提供程序旁的 ⓘ → 打开 NewFile。"
        }
        return "系统设置 → 通用 → 登录项与扩展 → 已添加的扩展 → 打开 NewFile 扩展。"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
                .padding(.bottom, 32)

            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 28) {
                    StepView(
                        badge: .number(1, isComplete: status.extensionEnabled),
                        title: "启用 Finder 扩展",
                        description: .path(Self.extensionSettingsPath),
                        primaryButton: PrimaryButton(
                            title: status.extensionEnabled
                                ? "在系统设置中管理"
                                : "打开登录项与扩展",
                            action: openExtensionsSettings,
                            prominent: !status.extensionEnabled
                        )
                    )
                    // Checkmark stays on hasUsedAction: it's the only in-app proof
                    // the extension actually fired end to end.
                    StepView(
                        badge: .number(2, isComplete: status.hasUsedAction),
                        title: "添加和自定文件类型",
                        description: .twoLine(
                            primary: "选取在 Finder 窗口中点按右键时显示的文件类型。",
                            secondary: status.hasUsedAction
                                ? "已就绪：NewFile 已通过 Finder 创建文件。"
                                : "在文件夹中点按右键，选取新建纯文本文稿。成功创建后将显示勾号。"
                        ),
                        primaryButton: PrimaryButton(
                            title: "自定文件类型…",
                            action: { PreferencesWindowController.shared.show() },
                            // One loud button at a time: step 1 owns it until the
                            // extension is on.
                            prominent: status.extensionEnabled && !status.hasUsedAction
                        )
                    )
                }
                StepView(
                    badge: .optional,
                    title: "添加工具栏按钮",
                    titlePrefix: "可选",
                    description: .pathWithNote(
                        path: "显示 → 自定工具栏… → 将 NewFile 图标拖入工具栏。",
                        note: "在 iCloud 云盘文件夹中使用工具栏按钮；macOS 会隐藏第三方右键菜单。"
                    ),
                    primaryButton: nil
                )
                .padding(.top, 40)
            }

            Spacer(minLength: 24)

            footer
        }
        .padding(.horizontal, horizontalPadding)
        .padding(.top, 40)
        .padding(.bottom, 24)
        .frame(minWidth: 540, minHeight: 420)
        .onReceive(NotificationCenter.default.publisher(
            for: NSApplication.didBecomeActiveNotification
        )) { _ in status.refresh() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("NewFile")
                .font(.system(.largeTitle).weight(.semibold))
            Text("为 macOS 添加新建文件功能。")
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }

    private var footer: some View {
        HStack(spacing: 12) {
            Spacer()
            if !status.extensionEnabled {
                Button("刷新状态", action: status.refresh)
                    .buttonStyle(.link)
                    .font(.caption)
            }
            Link("github.com/mariusgm/newfile",
                 destination: URL(string: "https://github.com/mariusgm/newfile")!)
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
    }

    private func openExtensionsSettings() {
        FIFinderSyncController.showExtensionManagementInterface()
    }
}

// MARK: - Step

private struct PrimaryButton {
    let title: String
    let action: () -> Void
    var prominent: Bool = true
}

private enum StepDescription {
    case path(String)
    case twoLine(primary: String, secondary: String)
    case pathWithNote(path: String, note: String)
}

private enum StepBadgeKind {
    case number(Int, isComplete: Bool)
    case optional
}

private struct StepView: View {
    let badge: StepBadgeKind
    let title: String
    var titlePrefix: String? = nil
    let description: StepDescription
    let primaryButton: PrimaryButton?

    private var isComplete: Bool {
        if case .number(_, let done) = badge { return done }
        return false
    }
    private var isOptional: Bool {
        if case .optional = badge { return true }
        return false
    }

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            StepBadge(kind: badge)
                .padding(.top, 2)

            VStack(alignment: .leading, spacing: 4) {
                titleRow
                descriptionView
                    .fixedSize(horizontal: false, vertical: true)

                if let button = primaryButton {
                    Group {
                        if button.prominent {
                            Button(button.title, action: button.action)
                                .buttonStyle(.borderedProminent)
                                .controlSize(.large)
                        } else {
                            Button(button.title, action: button.action)
                                .buttonStyle(.bordered)
                                .controlSize(.regular)
                        }
                    }
                    .padding(.top, button.prominent ? 10 : 6)
                }
            }
        }
    }

    @ViewBuilder
    private var titleRow: some View {
        if let prefix = titlePrefix {
            VStack(alignment: .leading, spacing: 4) {
                Text(prefix)
                    .font(.caption2.weight(.semibold))
                    .tracking(0.8)
                    .foregroundStyle(.tertiary)
                Text(title)
                    .font(.headline)
                    .foregroundStyle(isOptional ? .secondary : .primary)
            }
        } else {
            Text(title)
                .font(.headline)
                .foregroundStyle(isComplete ? .secondary : .primary)
        }
    }

    @ViewBuilder
    private var descriptionView: some View {
        switch description {
        case .path(let text):
            Text(text)
                .font(.system(.callout, design: .monospaced))
                .foregroundStyle(.secondary)
        case .pathWithNote(let path, let note):
            VStack(alignment: .leading, spacing: 2) {
                Text(path)
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(.secondary)
                Text(note)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        case .twoLine(let primary, let secondary):
            VStack(alignment: .leading, spacing: 2) {
                Text(primary)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text(secondary)
                    .font(.caption)
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

private struct StepBadge: View {
    let kind: StepBadgeKind

    var body: some View {
        ZStack {
            switch kind {
            case .number(let n, let isComplete):
                Circle()
                    .fill(isComplete ? Color.green : Color.accentColor)
                    .frame(width: 22, height: 22)
                if isComplete {
                    Image(systemName: "checkmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.white)
                } else {
                    Text("\(n)")
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                        .monospacedDigit()
                }
            case .optional:
                // No glyph — let the OPTIONAL label carry hierarchy.
                // Transparent placeholder preserves column alignment with
                // the numbered steps above.
                Color.clear
                    .frame(width: 22, height: 22)
            }
        }
        .accessibilityLabel(accessibilityLabel)
    }

    private var accessibilityLabel: String {
        switch kind {
        case .number(let n, let done):
            return done ? "Step \(n), complete" : "Step \(n)"
        case .optional:
            return "Optional step"
        }
    }
}

#Preview {
    ContentView()
        .frame(width: 540, height: 420)
}
