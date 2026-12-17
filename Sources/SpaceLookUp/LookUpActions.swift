import CoreGraphics
import Foundation

enum LookUpActions {
    private static let ansiDKeyCode: CGKeyCode = 2
    static let syntheticEventTag: Int64 = 0x5350_4C4B // "SPLK"

    /// Sends Cmd + Ctrl + D using the virtual key code that outputs "d" in the active keyboard layout.
    static func sendCmdCtrlD(keyCode: CGKeyCode = ansiDKeyCode) {
        let source = CGEventSource(stateID: .combinedSessionState)
        let flags: CGEventFlags = [.maskCommand, .maskControl]

        if let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true) {
            keyDown.flags = flags
            keyDown.setIntegerValueField(.eventSourceUserData, value: syntheticEventTag)
            keyDown.post(tap: .cghidEventTap)
        }

        if let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) {
            keyUp.flags = flags
            keyUp.setIntegerValueField(.eventSourceUserData, value: syntheticEventTag)
            keyUp.post(tap: .cghidEventTap)
        }
    }
}
