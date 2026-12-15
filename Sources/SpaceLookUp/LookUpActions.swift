import AppKit
import ApplicationServices
import Foundation

enum LookUpActionResult: Sendable {
    case sentCmdCtrlD
    case clickedLookUpMenuItem(String)
    case noContextMenuOpened
    case noLookUpItemInMenu
}

enum LookUpActions {
    private static let ansiDKeyCode: CGKeyCode = 2
    private static let escapeKeyCode: CGKeyCode = 53
    static let syntheticEventTag: Int64 = 0x5350_4C4B // "SPLK"

    /// Sends Cmd + Ctrl + D using the virtual key code that outputs "d" in the active keyboard layout.
    static func sendCmdCtrlD(keyCode: CGKeyCode = ansiDKeyCode) -> LookUpActionResult {
        let source = CGEventSource(stateID: .hidSystemState)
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

        return .sentCmdCtrlD
    }

    /// Right-clicks at the cursor location, locates the "Look Up “word”" context menu item,
    /// and presses it. If a menu opens without a Look Up item, dismisses it with Escape.
    static func performRightClickLookUp(at point: CGPoint) -> LookUpActionResult {
        postRightClick(at: point)

        let deadline = Date().addingTimeInterval(0.85)
        var sawAnyMenu = false

        while Date() < deadline {
            Thread.sleep(forTimeInterval: 0.03)

            if let match = findLookUpMenuItem(near: point, sawAnyMenu: &sawAnyMenu) {
                if triggerMenuItem(match.element) {
                    return .clickedLookUpMenuItem(match.title)
                }
            }
        }

        if sawAnyMenu {
            postEscape()
            return .noLookUpItemInMenu
        }

        return .noContextMenuOpened
    }

    private static func postRightClick(at point: CGPoint) {
        let source = CGEventSource(stateID: .hidSystemState)

        if let move = CGEvent(
            mouseEventSource: source,
            mouseType: .mouseMoved,
            mouseCursorPosition: point,
            mouseButton: .left
        ) {
            move.setIntegerValueField(.eventSourceUserData, value: syntheticEventTag)
            move.post(tap: .cghidEventTap)
        }

        if let mouseDown = CGEvent(
            mouseEventSource: source,
            mouseType: .rightMouseDown,
            mouseCursorPosition: point,
            mouseButton: .right
        ) {
            mouseDown.flags = []
            mouseDown.setIntegerValueField(.mouseEventClickState, value: 1)
            mouseDown.setIntegerValueField(.eventSourceUserData, value: syntheticEventTag)
            mouseDown.post(tap: .cghidEventTap)
        }

        Thread.sleep(forTimeInterval: 0.02)

        if let mouseUp = CGEvent(
            mouseEventSource: source,
            mouseType: .rightMouseUp,
            mouseCursorPosition: point,
            mouseButton: .right
        ) {
            mouseUp.flags = []
            mouseUp.setIntegerValueField(.mouseEventClickState, value: 1)
            mouseUp.setIntegerValueField(.eventSourceUserData, value: syntheticEventTag)
            mouseUp.post(tap: .cghidEventTap)
        }
    }

    private static func postLeftClick(at point: CGPoint) {
        let source = CGEventSource(stateID: .hidSystemState)

        if let mouseDown = CGEvent(
            mouseEventSource: source,
            mouseType: .leftMouseDown,
            mouseCursorPosition: point,
            mouseButton: .left
        ) {
            mouseDown.flags = []
            mouseDown.setIntegerValueField(.mouseEventClickState, value: 1)
            mouseDown.setIntegerValueField(.eventSourceUserData, value: syntheticEventTag)
            mouseDown.post(tap: .cghidEventTap)
        }

        Thread.sleep(forTimeInterval: 0.02)

        if let mouseUp = CGEvent(
            mouseEventSource: source,
            mouseType: .leftMouseUp,
            mouseCursorPosition: point,
            mouseButton: .left
        ) {
            mouseUp.flags = []
            mouseUp.setIntegerValueField(.mouseEventClickState, value: 1)
            mouseUp.setIntegerValueField(.eventSourceUserData, value: syntheticEventTag)
            mouseUp.post(tap: .cghidEventTap)
        }
    }

    private static func postEscape() {
        let source = CGEventSource(stateID: .hidSystemState)

        if let keyDown = CGEvent(keyboardEventSource: source, virtualKey: escapeKeyCode, keyDown: true) {
            keyDown.flags = []
            keyDown.setIntegerValueField(.eventSourceUserData, value: syntheticEventTag)
            keyDown.post(tap: .cghidEventTap)
        }

        if let keyUp = CGEvent(keyboardEventSource: source, virtualKey: escapeKeyCode, keyDown: false) {
            keyUp.flags = []
            keyUp.setIntegerValueField(.eventSourceUserData, value: syntheticEventTag)
            keyUp.post(tap: .cghidEventTap)
        }
    }

    private static func findLookUpMenuItem(
        near point: CGPoint,
        sawAnyMenu: inout Bool
    ) -> (element: AXUIElement, title: String)? {
        var menus: [AXUIElement] = []
        let systemWide = AXUIElementCreateSystemWide()

        // 1. Fast hit-test around the right-click point (works even for helper/XPC-hosted menus)
        let offsets: [(CGFloat, CGFloat)] = [
            (24, 24), (48, 36), (24, -24), (-24, 24), (-24, -24), (72, 24), (24, 72)
        ]
        for (dx, dy) in offsets {
            var hit: AXUIElement?
            if AXUIElementCopyElementAtPosition(systemWide, Float(point.x + dx), Float(point.y + dy), &hit) == .success,
               let hitElement = hit,
               let menu = ancestorMenu(of: hitElement) {
                menus.append(menu)
                break
            }
        }

        // 2. Check the frontmost / focused application's direct children and focused element
        var appElements: [AXUIElement] = []
        if let focusedApp = AXCursorInspector.copyElementAttribute(systemWide, attribute: kAXFocusedApplicationAttribute as CFString) {
            appElements.append(focusedApp)
        }
        if let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier {
            appElements.append(AXUIElementCreateApplication(pid))
        }

        for appElement in appElements {
            for child in AXCursorInspector.copyElementArrayAttribute(appElement, attribute: kAXChildrenAttribute as CFString) {
                if AXCursorInspector.copyStringAttribute(child, attribute: kAXRoleAttribute as CFString) == "AXMenu" {
                    menus.append(child)
                }
            }

            if let focused = AXCursorInspector.copyElementAttribute(appElement, attribute: kAXFocusedUIElementAttribute as CFString) {
                if let menu = ancestorMenu(of: focused) {
                    menus.append(menu)
                }
            }

            if !menus.isEmpty {
                break
            }
        }

        if !menus.isEmpty {
            sawAnyMenu = true
        }

        for menu in menus {
            if let match = searchMenu(menu, depth: 0) {
                return match
            }
        }

        return nil
    }

    private static func ancestorMenu(of element: AXUIElement) -> AXUIElement? {
        var current: AXUIElement? = element
        var depth = 0
        while let node = current, depth < 6 {
            if AXCursorInspector.copyStringAttribute(node, attribute: kAXRoleAttribute as CFString) == "AXMenu" {
                return node
            }
            current = AXCursorInspector.copyElementAttribute(node, attribute: kAXParentAttribute as CFString)
            depth += 1
        }
        return nil
    }

    private static func searchMenu(_ menu: AXUIElement, depth: Int) -> (element: AXUIElement, title: String)? {
        guard depth < 3 else { return nil }
        let children = AXCursorInspector.copyElementArrayAttribute(menu, attribute: kAXChildrenAttribute as CFString)
        for child in children {
            let role = AXCursorInspector.copyStringAttribute(child, attribute: kAXRoleAttribute as CFString)
            if role == "AXMenuItem" {
                if let title = menuItemLabel(for: child),
                   LookUpMenuMatcher.isLookUpMenuItem(title: title) {
                    return (child, title)
                }
            } else if role == "AXMenu" || role == "AXGroup" {
                if let nested = searchMenu(child, depth: depth + 1) {
                    return nested
                }
            }
        }
        return nil
    }

    private static func menuItemLabel(for item: AXUIElement) -> String? {
        if let title = AXCursorInspector.copyStringAttribute(item, attribute: kAXTitleAttribute as CFString),
           !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return title
        }
        if let desc = AXCursorInspector.copyStringAttribute(item, attribute: kAXDescriptionAttribute as CFString),
           !desc.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return desc
        }
        for sub in AXCursorInspector.copyElementArrayAttribute(item, attribute: kAXChildrenAttribute as CFString) {
            if let val = AXCursorInspector.copyStringAttribute(sub, attribute: kAXValueAttribute as CFString),
               !val.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return val
            }
            if let title = AXCursorInspector.copyStringAttribute(sub, attribute: kAXTitleAttribute as CFString),
               !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return title
            }
        }
        return nil
    }

    private static func triggerMenuItem(_ item: AXUIElement) -> Bool {
        if AXUIElementPerformAction(item, kAXPressAction as CFString) == .success {
            return true
        }

        // Fallback: click the center of the menu item's frame
        if let center = centerPoint(of: item) {
            postLeftClick(at: center)
            return true
        }

        return false
    }

    private static func centerPoint(of element: AXUIElement) -> CGPoint? {
        var posRef: CFTypeRef?
        var sizeRef: CFTypeRef?

        guard AXUIElementCopyAttributeValue(element, kAXPositionAttribute as CFString, &posRef) == .success,
              AXUIElementCopyAttributeValue(element, kAXSizeAttribute as CFString, &sizeRef) == .success,
              let posValue = posRef,
              let sizeValue = sizeRef,
              CFGetTypeID(posValue) == AXValueGetTypeID(),
              CFGetTypeID(sizeValue) == AXValueGetTypeID() else {
            return nil
        }

        var origin = CGPoint.zero
        var size = CGSize.zero
        guard AXValueGetValue(posValue as! AXValue, .cgPoint, &origin),
              AXValueGetValue(sizeValue as! AXValue, .cgSize, &size) else {
            return nil
        }

        return CGPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)
    }
}
