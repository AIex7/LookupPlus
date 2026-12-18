import AppKit
import Combine
import SwiftUI

@MainActor
final class MenuBarController: NSObject, NSMenuDelegate {
    private let manager: SpaceInterceptManager
    private let statusItem: NSStatusItem
    private let menu: NSMenu
    private var cancellables = Set<AnyCancellable>()

    private let headerItem = NSMenuItem()
    private let statusInfoItem = NSMenuItem()
    private let autoOffItem = NSMenuItem()
    private let shortcutMenuItem: NSMenuItem
    private let permissionSeparator = NSMenuItem.separator()
    private let grantAccessItem: NSMenuItem
    private let openSettingsItem: NSMenuItem
    private var shortcutWindowController: ShortcutRecorderWindowController?

    private static let menuWidth: CGFloat = 248

    init(manager: SpaceInterceptManager) {
        self.manager = manager
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.menu = NSMenu()

        self.shortcutMenuItem = NSMenuItem(
            title: "Change Toggle Shortcut…",
            action: #selector(openShortcutRecorder),
            keyEquivalent: ""
        )
        self.grantAccessItem = NSMenuItem(
            title: "Grant Accessibility Access…",
            action: #selector(grantAccess),
            keyEquivalent: ""
        )
        self.openSettingsItem = NSMenuItem(
            title: "Open Accessibility Settings…",
            action: #selector(openSettings),
            keyEquivalent: ""
        )

        super.init()

        configureStatusItem()
        configureMenu()
        bindState()
    }

    private func configureStatusItem() {
        updateStatusIcon()
        statusItem.menu = menu
    }

    private func configureMenu() {
        menu.delegate = self
        menu.autoenablesItems = false

        let headerView = NSHostingView(rootView: ControlCenterHeaderView(manager: manager))
        headerView.frame = NSRect(x: 0, y: 0, width: Self.menuWidth, height: 42)
        headerItem.view = headerView

        let statusView = NSHostingView(rootView: ControlCenterStatusView(manager: manager))
        statusView.frame = NSRect(x: 0, y: 0, width: Self.menuWidth, height: 42)
        statusInfoItem.view = statusView

        let autoOffView = NSHostingView(rootView: ControlCenterAutoOffView(manager: manager))
        autoOffView.frame = NSRect(x: 0, y: 0, width: Self.menuWidth, height: 32)
        autoOffItem.view = autoOffView

        shortcutMenuItem.target = self
        shortcutMenuItem.image = NSImage(systemSymbolName: "command", accessibilityDescription: nil)

        grantAccessItem.target = self
        grantAccessItem.image = NSImage(systemSymbolName: "lock.shield", accessibilityDescription: nil)

        openSettingsItem.target = self
        openSettingsItem.image = NSImage(systemSymbolName: "gear", accessibilityDescription: nil)

        let quitItem = NSMenuItem(
            title: "Quit SpaceLookUp",
            action: #selector(quitApp),
            keyEquivalent: "q"
        )
        quitItem.target = self

        menu.addItem(headerItem)
        menu.addItem(.separator())
        menu.addItem(statusInfoItem)
        menu.addItem(.separator())
        menu.addItem(autoOffItem)
        menu.addItem(shortcutMenuItem)
        menu.addItem(permissionSeparator)
        menu.addItem(grantAccessItem)
        menu.addItem(openSettingsItem)
        menu.addItem(.separator())
        menu.addItem(quitItem)

        updatePermissionItems()
    }

    private func bindState() {
        manager.$isEnabled
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateStatusIcon()
            }
            .store(in: &cancellables)

        manager.$toggleShortcut
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateStatusIcon()
            }
            .store(in: &cancellables)

        manager.$hasAccessibilityPermission
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updatePermissionItems()
            }
            .store(in: &cancellables)
    }

    private func updateStatusIcon() {
        guard let button = statusItem.button else { return }
        button.image = Self.makeMenuBarIcon(isEnabled: manager.isEnabled)
        let shortcutText = manager.toggleShortcut.displayString
        button.toolTip = manager.isEnabled
            ? "SpaceLookUp: On (\(shortcutText) to toggle)"
            : "SpaceLookUp: Off (\(shortcutText) to toggle)"
    }

    private static func makeMenuBarIcon(isEnabled: Bool) -> NSImage {
        let size = NSSize(width: 20, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let config = NSImage.SymbolConfiguration(
                pointSize: 15,
                weight: isEnabled ? .semibold : .regular
            )
            guard let baseSymbol = NSImage(systemSymbolName: "magnifyingglass", accessibilityDescription: "SpaceLookUp")?
                .withSymbolConfiguration(config) else {
                return false
            }

            let tintColor = isEnabled
                ? NSColor.systemBlue
                : NSColor.labelColor.withAlphaComponent(0.45)

            let tintedSymbol = NSImage(size: baseSymbol.size, flipped: false) { symRect in
                baseSymbol.draw(in: symRect)
                tintColor.set()
                symRect.fill(using: .sourceAtop)
                return true
            }

            let symSize = tintedSymbol.size
            let drawRect = NSRect(
                x: (rect.width - symSize.width) / 2,
                y: (rect.height - symSize.height) / 2,
                width: symSize.width,
                height: symSize.height
            )
            tintedSymbol.draw(in: drawRect)
            return true
        }
        image.isTemplate = false
        return image
    }

    private func updatePermissionItems() {
        let needsPermission = !manager.hasAccessibilityPermission
        permissionSeparator.isHidden = !needsPermission
        grantAccessItem.isHidden = !needsPermission
        openSettingsItem.isHidden = !needsPermission
    }

    func menuWillOpen(_ menu: NSMenu) {
        manager.refreshPermissionStatus()
        manager.refreshKeyboardLayout()
        updatePermissionItems()
    }

    @objc private func openShortcutRecorder() {
        if shortcutWindowController == nil {
            shortcutWindowController = ShortcutRecorderWindowController(manager: manager)
        }
        shortcutWindowController?.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func grantAccess() {
        manager.requestAccessibilityPermission()
    }

    @objc private func openSettings() {
        manager.openAccessibilitySettings()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

private struct ControlCenterHeaderView: View {
    @ObservedObject var manager: SpaceInterceptManager

    var body: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 1) {
                Text("SpaceLookUp")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.primary)

                Text("Toggle with \(manager.toggleShortcut.displayString)")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
            }

            Spacer()

            Toggle("", isOn: $manager.isEnabled)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ControlCenterAutoOffView: View {
    @ObservedObject var manager: SpaceInterceptManager

    var body: some View {
        HStack(spacing: 8) {
            Text("Auto-Off on Typing")
                .font(.system(size: 13))
                .foregroundStyle(.primary)

            Spacer()

            Toggle("", isOn: $manager.autoTurnOffOnTyping)
                .toggleStyle(.switch)
                .controlSize(.small)
                .labelsHidden()
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct ControlCenterStatusView: View {
    @ObservedObject var manager: SpaceInterceptManager

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle()
                    .fill(statusDotColor)
                    .frame(width: 7, height: 7)

                Text(manager.lastActionSummary)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            HStack(spacing: 5) {
                Image(systemName: "keyboard")
                    .font(.system(size: 10))
                    .foregroundStyle(.tertiary)

                Text("Layout: \(manager.currentLayoutName)")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
        }
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var statusDotColor: Color {
        if !manager.hasAccessibilityPermission {
            return .orange
        }
        return manager.isEnabled ? .green : .secondary
    }
}

@MainActor
final class ShortcutRecorderWindowController: NSWindowController, NSWindowDelegate {
    private let manager: SpaceInterceptManager

    init(manager: SpaceInterceptManager) {
        self.manager = manager

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 156),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        panel.title = "Toggle Shortcut"
        panel.isReleasedWhenClosed = false
        panel.level = .floating
        panel.center()

        super.init(window: panel)
        panel.delegate = self

        let hosting = NSHostingView(rootView: ShortcutRecorderView(manager: manager, onClose: { [weak self] in
            self?.close()
        }))
        panel.contentView = hosting
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func showWindow(_ sender: Any?) {
        window?.center()
        super.showWindow(sender)
        window?.makeKeyAndOrderFront(sender)
    }

    func windowWillClose(_ notification: Notification) {
        manager.isRecordingShortcut = false
    }
}

@MainActor
private final class ShortcutRecorderModel: ObservableObject {
    @Published var isRecording = false
    private var keyMonitor: Any?

    func toggleRecording(manager: SpaceInterceptManager) {
        if isRecording {
            stopRecording(manager: manager)
        } else {
            startRecording(manager: manager)
        }
    }

    func startRecording(manager: SpaceInterceptManager) {
        isRecording = true
        manager.isRecordingShortcut = true

        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53 && event.modifierFlags.intersection([.command, .control, .option, .shift]).isEmpty {
                self.stopRecording(manager: manager)
                return nil
            }

            let cgFlags = Self.cgModifiers(from: event.modifierFlags)
            guard !cgFlags.isEmpty else {
                NSSound.beep()
                return nil
            }

            manager.toggleShortcut = ToggleShortcut(keyCode: event.keyCode, modifiers: cgFlags.rawValue)
            self.stopRecording(manager: manager)
            return nil
        }
    }

    func stopRecording(manager: SpaceInterceptManager) {
        isRecording = false
        manager.isRecordingShortcut = false
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private static func cgModifiers(from flags: NSEvent.ModifierFlags) -> CGEventFlags {
        var result: CGEventFlags = []
        if flags.contains(.command) { result.insert(.maskCommand) }
        if flags.contains(.control) { result.insert(.maskControl) }
        if flags.contains(.option) { result.insert(.maskAlternate) }
        if flags.contains(.shift) { result.insert(.maskShift) }
        return result
    }
}

private struct ShortcutRecorderView: View {
    @ObservedObject var manager: SpaceInterceptManager
    @ObservedObject var recorder = ShortcutRecorderModel()
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Text("Global Toggle Shortcut")
                .font(.headline)

            Button {
                recorder.toggleRecording(manager: manager)
            } label: {
                Text(recorder.isRecording ? "Press shortcut…" : manager.toggleShortcut.displayString)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .frame(minWidth: 160)
                    .padding(.vertical, 8)
                    .padding(.horizontal, 14)
                    .background(
                        RoundedRectangle(cornerRadius: 8)
                            .fill(recorder.isRecording ? Color.accentColor.opacity(0.16) : Color.primary.opacity(0.08))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .strokeBorder(recorder.isRecording ? Color.accentColor : Color.clear, lineWidth: 1.5)
                    )
            }
            .buttonStyle(.plain)

            Text(recorder.isRecording ? "Press a modifier + key (Esc to cancel)" : "Click above to record a new shortcut")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack {
                Button("Reset to ⌥Space") {
                    recorder.stopRecording(manager: manager)
                    manager.toggleShortcut = .defaultShortcut
                }
                .disabled(manager.toggleShortcut == .defaultShortcut && !recorder.isRecording)

                Spacer()

                Button("Done") {
                    recorder.stopRecording(manager: manager)
                    onClose()
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(18)
        .frame(width: 320)
        .onDisappear {
            recorder.stopRecording(manager: manager)
        }
    }
}

@MainActor
final class MenuBarAppDelegate: NSObject, NSApplicationDelegate {
    private var manager: SpaceInterceptManager?
    private var menuBarController: MenuBarController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        let manager = SpaceInterceptManager()
        self.manager = manager
        self.menuBarController = MenuBarController(manager: manager)
    }
}

@main
@MainActor
enum SpaceLookUpMain {
    private static let appDelegate = MenuBarAppDelegate()

    static func main() {
        let app = NSApplication.shared
        app.delegate = appDelegate
        app.run()
    }
}
