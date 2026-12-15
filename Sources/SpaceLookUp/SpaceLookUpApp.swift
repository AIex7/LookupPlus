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
    private let permissionSeparator = NSMenuItem.separator()
    private let grantAccessItem: NSMenuItem
    private let openSettingsItem: NSMenuItem

    private static let menuWidth: CGFloat = 248

    init(manager: SpaceInterceptManager) {
        self.manager = manager
        self.statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        self.menu = NSMenu()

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
        button.toolTip = manager.isEnabled
            ? "SpaceLookUp: On (⌥Space to toggle)"
            : "SpaceLookUp: Off (⌥Space to toggle)"
    }

    private static func makeMenuBarIcon(isEnabled: Bool) -> NSImage {
        let size = NSSize(width: 22, height: 18)
        let image = NSImage(size: size, flipped: false) { rect in
            let symbolName = isEnabled ? "character.book.closed.fill" : "character.book.closed"
            let config = NSImage.SymbolConfiguration(pointSize: 14.5, weight: .medium)
            guard let baseSymbol = NSImage(systemSymbolName: symbolName, accessibilityDescription: "SpaceLookUp")?
                .withSymbolConfiguration(config) else {
                return false
            }

            let tintColor = isEnabled
                ? NSColor.labelColor
                : NSColor.labelColor.withAlphaComponent(0.45)

            let tintedSymbol = NSImage(size: baseSymbol.size, flipped: false) { symRect in
                baseSymbol.draw(in: symRect)
                tintColor.set()
                symRect.fill(using: .sourceAtop)
                return true
            }

            let symSize = tintedSymbol.size
            let drawRect = NSRect(
                x: (rect.width - symSize.width) / 2 - (isEnabled ? 1.5 : 0),
                y: (rect.height - symSize.height) / 2,
                width: symSize.width,
                height: symSize.height
            )
            tintedSymbol.draw(in: drawRect)

            if isEnabled {
                let dotDiameter: CGFloat = 5.5
                let haloPadding: CGFloat = 1.5
                let dotRect = NSRect(
                    x: rect.maxX - dotDiameter - 1.0,
                    y: 1.5,
                    width: dotDiameter,
                    height: dotDiameter
                )

                // Clear a crisp halo behind the dot so it separates cleanly from the book icon
                if let ctx = NSGraphicsContext.current?.cgContext {
                    ctx.saveGState()
                    ctx.setBlendMode(.clear)
                    let haloRect = dotRect.insetBy(dx: -haloPadding, dy: -haloPadding)
                    ctx.fillEllipse(in: haloRect)
                    ctx.restoreGState()
                }

                NSColor.systemGreen.setFill()
                NSBezierPath(ovalIn: dotRect).fill()
            }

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

                Text("Toggle with ⌥Space")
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
