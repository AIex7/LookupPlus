import ApplicationServices
import Foundation

public struct CursorNodeInfo: Sendable, Equatable {
    public let role: String?
    public let subrole: String?
    public let roleDescription: String?
    public let identifier: String?
    public let description: String?
    public let hasSelectedText: Bool

    public init(
        role: String? = nil,
        subrole: String? = nil,
        roleDescription: String? = nil,
        identifier: String? = nil,
        description: String? = nil,
        hasSelectedText: Bool = false
    ) {
        self.role = role
        self.subrole = subrole
        self.roleDescription = roleDescription
        self.identifier = identifier
        self.description = description
        self.hasSelectedText = hasSelectedText
    }
}

public enum CursorTargetKind: Equatable, Sendable {
    case liveImageText
    case regularText
}

/// Pure classifier that decides whether the Accessibility hierarchy under the mouse cursor
/// represents Live Text inside an image vs regular selectable/hoverable text.
public enum CursorTextClassifier {
    private static let liveTextKeywords = [
        "vkc",
        "imageanalysis",
        "livetext",
        "live text",
        "visionkit"
    ]

    public static func classify(
        cursorChain: [CursorNodeInfo],
        focusedNodeHasSelectedText: Bool = false
    ) -> CursorTargetKind {
        for node in cursorChain {
            if isLiveTextOrImageNode(node) {
                return .liveImageText
            }
        }

        // If the cursor is directly on an unknown/generic overlay (not a standard text control)
        // while text is actively selected in the focused element, prefer the right-click Look Up flow.
        if let topRole = cursorChain.first?.role,
           topRole == "AXUnknown",
           focusedNodeHasSelectedText {
            return .liveImageText
        }

        return .regularText
    }

    public static func isLiveTextOrImageNode(_ node: CursorNodeInfo) -> Bool {
        if node.role == "AXImage" {
            return true
        }

        let searchableFields = [
            node.subrole,
            node.roleDescription,
            node.identifier,
            node.description
        ]

        for field in searchableFields {
            guard let lower = field?.lowercased(), !lower.isEmpty else { continue }
            if liveTextKeywords.contains(where: { lower.contains($0) }) {
                return true
            }
        }

        return false
    }
}

/// Pure matcher for the macOS context menu "Look Up “word”" item.
public enum LookUpMenuMatcher {
    public static func isLookUpMenuItem(title: String) -> Bool {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let lower = trimmed.lowercased()
        return lower == "look up"
            || lower.hasPrefix("look up ")
            || lower.hasPrefix("look up“")
            || lower.hasPrefix("look up\"")
    }
}

/// Queries the macOS Accessibility hierarchy at a given screen point.
enum AXCursorInspector {
    static func inspect(at point: CGPoint) -> (chain: [CursorNodeInfo], focusedHasSelection: Bool) {
        let systemWide = AXUIElementCreateSystemWide()

        var elementRef: AXUIElement?
        let result = AXUIElementCopyElementAtPosition(
            systemWide,
            Float(point.x),
            Float(point.y),
            &elementRef
        )

        var chain: [CursorNodeInfo] = []
        if result == .success, let startElement = elementRef {
            var current: AXUIElement? = startElement
            var depth = 0
            while let node = current, depth < 10 {
                chain.append(nodeInfo(for: node))
                current = copyElementAttribute(node, attribute: kAXParentAttribute as CFString)
                depth += 1
            }
        }

        var focusedHasSelection = false
        if let focused = copyElementAttribute(systemWide, attribute: kAXFocusedUIElementAttribute as CFString) {
            focusedHasSelection = hasNonEmptySelectedText(focused)
        }

        return (chain, focusedHasSelection)
    }

    private static func nodeInfo(for element: AXUIElement) -> CursorNodeInfo {
        CursorNodeInfo(
            role: copyStringAttribute(element, attribute: kAXRoleAttribute as CFString),
            subrole: copyStringAttribute(element, attribute: kAXSubroleAttribute as CFString),
            roleDescription: copyStringAttribute(element, attribute: kAXRoleDescriptionAttribute as CFString),
            identifier: copyStringAttribute(element, attribute: kAXIdentifierAttribute as CFString),
            description: copyStringAttribute(element, attribute: kAXDescriptionAttribute as CFString),
            hasSelectedText: hasNonEmptySelectedText(element)
        )
    }

    private static func hasNonEmptySelectedText(_ element: AXUIElement) -> Bool {
        if let selected = copyStringAttribute(element, attribute: kAXSelectedTextAttribute as CFString),
           !selected.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return true
        }
        return false
    }

    static func copyStringAttribute(_ element: AXUIElement, attribute: CFString) -> String? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success else {
            return nil
        }
        return value as? String
    }

    static func copyElementAttribute(_ element: AXUIElement, attribute: CFString) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success,
              let cfValue = value,
              CFGetTypeID(cfValue) == AXUIElementGetTypeID() else {
            return nil
        }
        return (cfValue as! AXUIElement)
    }

    static func copyElementArrayAttribute(_ element: AXUIElement, attribute: CFString) -> [AXUIElement] {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, attribute, &value) == .success,
              let array = value as? [AXUIElement] else {
            return []
        }
        return array
    }
}
