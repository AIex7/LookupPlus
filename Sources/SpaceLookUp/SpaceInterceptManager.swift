import AppKit
import ApplicationServices
import Carbon
import Combine
import Foundation

@MainActor
final class SpaceInterceptManager: ObservableObject {
    @Published var isEnabled = false {
        didSet {
            if isEnabled != oldValue {
                updateListeningState()
            }
        }
    }

    @Published private(set) var hasAccessibilityPermission = false
    @Published private(set) var lastActionSummary = "Off"
    @Published private(set) var currentLayoutName = "Unknown"

    private static let spaceKeyCode: Int64 = 49

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var permissionTimer: Timer?
    private var inputSourceObserver: NSObjectProtocol?
    private var swallowingLookupSpace = false
    private var swallowingToggleSpace = false

    private let safariBridge = SafariExtensionBridge()
    private let definitionPresenter = NativeDefinitionPresenter()
    private var pendingAppKitPoint: NSPoint = .zero
    private var pendingDKeyCode: CGKeyCode = CGKeyCode(kVK_ANSI_D)

    init() {
        refreshPermissionStatus()
        if !hasAccessibilityPermission {
            startPermissionPolling()
        }
        refreshKeyboardLayout()

        inputSourceObserver = DistributedNotificationCenter.default().addObserver(
            forName: Notification.Name(kTISNotifySelectedKeyboardInputSourceChanged as String),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshKeyboardLayout()
            }
        }

        safariBridge.startListening { [weak self] message in
            self?.handleSafariBridgeMessage(message)
        }
    }

    deinit {
        if let runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), runLoopSource, .commonModes)
        }
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
        }
        if let inputSourceObserver {
            DistributedNotificationCenter.default().removeObserver(inputSourceObserver)
        }
        permissionTimer?.invalidate()
    }

    func refreshKeyboardLayout() {
        currentLayoutName = KeyboardLayoutResolver.currentLayoutName() ?? "Unknown"
    }

    func refreshPermissionStatus() {
        hasAccessibilityPermission = AXIsProcessTrusted()
        if hasAccessibilityPermission {
            stopPermissionPolling()
            ensureEventTapInstalledAndEnabled()
        }
    }

    func requestAccessibilityPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        hasAccessibilityPermission = AXIsProcessTrustedWithOptions(options)
        if !hasAccessibilityPermission {
            startPermissionPolling()
        } else {
            ensureEventTapInstalledAndEnabled()
        }
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    private func updateListeningState() {
        if isEnabled {
            refreshPermissionStatus()
            if hasAccessibilityPermission {
                ensureEventTapInstalledAndEnabled()
                lastActionSummary = "Listening for Space"
            } else {
                requestAccessibilityPermission()
                lastActionSummary = "Waiting for Accessibility permission"
            }
        } else {
            swallowingLookupSpace = false
            lastActionSummary = "Off"
        }
    }

    private func ensureEventTapInstalledAndEnabled() {
        if let eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: true)
            return
        }

        let mask: CGEventMask =
            (1 << CGEventType.keyDown.rawValue) |
            (1 << CGEventType.keyUp.rawValue)

        let refcon = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo else {
                    return Unmanaged.passUnretained(event)
                }
                let manager = Unmanaged<SpaceInterceptManager>.fromOpaque(userInfo).takeUnretainedValue()
                return MainActor.assumeIsolated {
                    manager.handleEvent(type: type, event: event)
                }
            },
            userInfo: refcon
        ) else {
            hasAccessibilityPermission = false
            startPermissionPolling()
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        eventTap = tap
        runLoopSource = source
    }

    private func handleEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let eventTap {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            swallowingLookupSpace = false
            swallowingToggleSpace = false
            return Unmanaged.passUnretained(event)
        }

        // Ignore our own synthetic events
        if event.getIntegerValueField(.eventSourceUserData) == LookUpActions.syntheticEventTag {
            return Unmanaged.passUnretained(event)
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        guard keyCode == Self.spaceKeyCode else {
            return Unmanaged.passUnretained(event)
        }

        if type == .keyUp {
            if swallowingToggleSpace {
                swallowingToggleSpace = false
                return nil
            }
            if swallowingLookupSpace {
                swallowingLookupSpace = false
                return nil
            }
            return Unmanaged.passUnretained(event)
        }

        if type == .keyDown {
            let relevantModifiers: CGEventFlags = [
                .maskCommand,
                .maskControl,
                .maskAlternate,
                .maskShift
            ]
            let activeModifiers = event.flags.intersection(relevantModifiers)
            let isAutorepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0

            // Option + Space toggles SpaceLookUp ON / OFF globally
            if activeModifiers == .maskAlternate {
                if isAutorepeat {
                    return swallowingToggleSpace ? nil : Unmanaged.passUnretained(event)
                }
                swallowingToggleSpace = true
                isEnabled.toggle()
                return nil
            }

            // Plain Space (no modifiers) triggers Look Up only when toggled ON
            guard isEnabled, activeModifiers.isEmpty else {
                return Unmanaged.passUnretained(event)
            }

            if isAutorepeat {
                return swallowingLookupSpace ? nil : Unmanaged.passUnretained(event)
            }

            swallowingLookupSpace = true
            triggerLookUp()
            return nil
        }

        return Unmanaged.passUnretained(event)
    }

    private func triggerLookUp() {
        let resolvedDKeyCode = KeyboardLayoutResolver.keyCode(for: "d") ?? CGKeyCode(kVK_ANSI_D)
        let appKitPoint = NSEvent.mouseLocation
        refreshKeyboardLayout()

        if !SafariExtensionBridge.isSafariFrontmost() {
            DispatchQueue.main.async { [weak self] in
                LookUpActions.sendCmdCtrlD(keyCode: resolvedDKeyCode)
                self?.lastActionSummary = "Looked up (⌘⌃D)"
            }
            return
        }

        pendingAppKitPoint = appKitPoint
        pendingDKeyCode = resolvedDKeyCode

        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            self.safariBridge.requestSafariCursorInspect(timeout: 0.25) { [weak self] in
                guard let self else { return }
                LookUpActions.sendCmdCtrlD(keyCode: self.pendingDKeyCode)
                self.lastActionSummary = "Safari fallback (⌘⌃D)"
            }
        }
    }

    private func handleSafariBridgeMessage(_ message: SafariBridgeMessage) {
        switch message {
        case .cmdCtrlD(let requestId):
            safariBridge.sendReply(requestId: requestId, matchedLength: 0)
            LookUpActions.sendCmdCtrlD(keyCode: pendingDKeyCode)
            lastActionSummary = "Media/Live Text → ⌘⌃D"

        case .lookupText(let text, let requestId, let distAbove, let distBelow):
            if let hit = LongestMatchDictionaryLookup.findLongestMatch(in: text, maxLength: 10) {
                safariBridge.sendReply(requestId: requestId, matchedLength: hit.count)
                definitionPresenter.showDefinition(
                    for: hit,
                    atAppKitPoint: pendingAppKitPoint,
                    distAbove: distAbove,
                    distBelow: distBelow
                )
                lastActionSummary = "Looked up “\(hit)”"
            } else {
                safariBridge.sendReply(requestId: requestId, matchedLength: 0)
                lastActionSummary = "No dictionary hit"
            }
        }
    }

    private func startPermissionPolling() {
        guard permissionTimer == nil else { return }
        permissionTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshPermissionStatus()
            }
        }
    }

    private func stopPermissionPolling() {
        permissionTimer?.invalidate()
        permissionTimer = nil
    }
}
