import AppKit
import CoreGraphics
import Foundation

enum SafariBridgeMessage {
    case cmdCtrlD(requestId: String?)
    case lookupText(text: String, requestId: String?, distAbove: CGFloat, distBelow: CGFloat)
}

/// Bridges the SpaceLookUp menu bar app with the embedded Safari Web Extension.
/// When Safari is frontmost, sends synthetic `F19` to the active page's content script,
/// which responds via `SafariWebExtensionHandler` -> `DistributedNotificationCenter`.
@MainActor
final class SafariExtensionBridge {
    static let messageNotificationName = Notification.Name("com.local.SpaceLookUp.safariMessage")
    static let replyNotificationName = Notification.Name("com.local.SpaceLookUp.safariReply")
    private static let f19KeyCode: CGKeyCode = 80
    private static let safariBundleIDs: Set<String> = [
        "com.apple.Safari",
        "com.apple.SafariTechnologyPreview"
    ]

    private var observer: NSObjectProtocol?
    private var pendingFallbackWorkItem: DispatchWorkItem?
    private var onMessage: ((SafariBridgeMessage) -> Void)?

    static func isSafariFrontmost() -> Bool {
        guard let bundleID = NSWorkspace.shared.frontmostApplication?.bundleIdentifier else {
            return false
        }
        return safariBundleIDs.contains(bundleID)
    }

    func startListening(onMessage: @escaping (SafariBridgeMessage) -> Void) {
        self.onMessage = onMessage
        guard observer == nil else { return }

        observer = DistributedNotificationCenter.default().addObserver(
            forName: Self.messageNotificationName,
            object: nil,
            queue: .main
        ) { [weak self] notification in
            var action = notification.userInfo?["action"] as? String
            var text = notification.userInfo?["text"] as? String
            var requestId = notification.userInfo?["requestId"] as? String
            var distAbove: CGFloat = 10
            var distBelow: CGFloat = 10

            if action == nil,
               let jsonString = notification.object as? String,
               let data = jsonString.data(using: .utf8),
               let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                action = dict["action"] as? String
                text = dict["text"] as? String
                requestId = dict["requestId"] as? String
                if let above = dict["distAbove"] as? NSNumber {
                    distAbove = CGFloat(above.doubleValue)
                }
                if let below = dict["distBelow"] as? NSNumber {
                    distBelow = CGFloat(below.doubleValue)
                }
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.pendingFallbackWorkItem?.cancel()
                self.pendingFallbackWorkItem = nil

                switch action {
                case "lookupText":
                    if let text, !text.isEmpty {
                        self.onMessage?(.lookupText(
                            text: text,
                            requestId: requestId,
                            distAbove: distAbove,
                            distBelow: distBelow
                        ))
                    } else {
                        self.onMessage?(.cmdCtrlD(requestId: requestId))
                    }
                default:
                    self.onMessage?(.cmdCtrlD(requestId: requestId))
                }
            }
        }
    }

    func stopListening() {
        pendingFallbackWorkItem?.cancel()
        pendingFallbackWorkItem = nil
        if let observer {
            DistributedNotificationCenter.default().removeObserver(observer)
            self.observer = nil
        }
    }

    /// Sends the matched character length back to `SafariWebExtensionHandler` so `content.js`
    /// can highlight the exact matched word via CSS Custom Highlight API.
    func sendReply(requestId: String?, matchedLength: Int) {
        guard let requestId, !requestId.isEmpty else { return }
        let payload: [String: Any] = [
            "requestId": requestId,
            "matchedLength": matchedLength
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let jsonString = String(data: data, encoding: .utf8) else {
            return
        }

        DistributedNotificationCenter.default().postNotificationName(
            Self.replyNotificationName,
            object: jsonString,
            userInfo: nil,
            deliverImmediately: true
        )
    }

    /// Triggers Safari's content script via synthetic `F19`. If the Safari extension
    /// doesn't reply within `timeout` (e.g., extension disabled or non-HTML page),
    /// calls `fallback`.
    func requestSafariCursorInspect(timeout: TimeInterval = 0.25, fallback: @escaping () -> Void) {
        pendingFallbackWorkItem?.cancel()

        let workItem = DispatchWorkItem { [weak self] in
            self?.pendingFallbackWorkItem = nil
            fallback()
        }
        pendingFallbackWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + timeout, execute: workItem)

        postF19Key()
    }

    private func postF19Key() {
        let source = CGEventSource(stateID: .combinedSessionState)

        if let keyDown = CGEvent(keyboardEventSource: source, virtualKey: Self.f19KeyCode, keyDown: true) {
            keyDown.flags = []
            keyDown.setIntegerValueField(.eventSourceUserData, value: LookUpActions.syntheticEventTag)
            keyDown.post(tap: .cghidEventTap)
        }

        if let keyUp = CGEvent(keyboardEventSource: source, virtualKey: Self.f19KeyCode, keyDown: false) {
            keyUp.flags = []
            keyUp.setIntegerValueField(.eventSourceUserData, value: LookUpActions.syntheticEventTag)
            keyUp.post(tap: .cghidEventTap)
        }
    }
}
