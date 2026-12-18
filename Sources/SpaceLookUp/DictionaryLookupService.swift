import AppKit
import CoreServices
import Foundation

/// Searches macOS installed dictionaries using longest-prefix matching from `maxLength` (default 10)
/// down to 1 character, returning the longest prefix that has a dictionary definition hit.
public enum LongestMatchDictionaryLookup {
    public typealias DefinitionChecker = (String) -> Bool

    public static let defaultMaxLength = 10

    /// Queries macOS's installed dictionaries (`DCSCopyTextDefinition`) for the longest match
    /// starting at index 0 of `text`, trying `min(maxLength, length)` down to `1` characters.
    public static func findLongestMatch(
        in text: String,
        maxLength: Int = defaultMaxLength,
        hasDefinition: DefinitionChecker = systemHasDefinition
    ) -> String? {
        let trimmed = text.trimmingCharacters(in: .newlines)
        let characters = Array(trimmed)
        let upperBound = min(maxLength, characters.count)
        guard upperBound > 0 else { return nil }

        for length in stride(from: upperBound, through: 1, by: -1) {
            let candidate = String(characters[0..<length])
            let stripped = candidate.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !stripped.isEmpty, stripped == candidate else {
                continue
            }
            if hasDefinition(candidate) {
                return candidate
            }
        }

        return nil
    }

    public static func systemHasDefinition(for term: String) -> Bool {
        let nsTerm = term as NSString
        guard nsTerm.length > 0 else { return false }
        let range = CFRange(location: 0, length: nsTerm.length)
        guard let definition = DCSCopyTextDefinition(nil, term as CFString, range)?.takeRetainedValue() as String? else {
            return false
        }
        return !definition.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}

/// Presents macOS's native Dictionary Look Up popover at the cursor with the full styling
/// of all installed macOS dictionaries via `NSView.showDefinition`.
@MainActor
final class NativeDefinitionPresenter {
    private var anchorPanel: NSPanel?

    func showDefinition(
        for term: String,
        atAppKitPoint nsPoint: NSPoint,
        distAbove: CGFloat = 10,
        distBelow: CGFloat = 10
    ) {
        let panel = ensureAnchorPanel()
        let gap: CGFloat = 6

        // Anchor to the bottom edge of the word when macOS will open the popover below
        // (more space below than above), or the top edge when macOS will flip it above.
        let screen = NSScreen.screens.first { $0.frame.contains(nsPoint) } ?? NSScreen.main
        let anchorY: CGFloat
        if let visible = screen?.visibleFrame {
            let spaceAbove = visible.maxY - nsPoint.y
            let spaceBelow = nsPoint.y - visible.minY
            if spaceBelow >= spaceAbove {
                anchorY = nsPoint.y - distBelow - gap
            } else {
                anchorY = nsPoint.y + distAbove + gap
            }
        } else {
            anchorY = nsPoint.y - distBelow - gap
        }

        panel.setFrameOrigin(NSPoint(x: nsPoint.x, y: anchorY))
        panel.orderFront(nil)

        let attributed = NSAttributedString(
            string: term,
            attributes: [
                .font: NSFont.systemFont(ofSize: 0.01),
                .foregroundColor: NSColor.clear
            ]
        )
        let fullRange = NSRange(location: 0, length: (term as NSString).length)

        panel.contentView?.showDefinition(
            for: attributed,
            range: fullRange,
            options: nil,
            baselineOriginProvider: { _ in NSPoint(x: 0, y: 0) }
        )
    }

    private func ensureAnchorPanel() -> NSPanel {
        if let anchorPanel {
            return anchorPanel
        }

        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 2, height: 2),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.alphaValue = 0
        panel.hasShadow = false
        panel.level = .floating
        panel.ignoresMouseEvents = true
        panel.collectionBehavior = [.canJoinAllSpaces, .transient]
        panel.contentView = NSView(frame: NSRect(x: 0, y: 0, width: 2, height: 2))

        self.anchorPanel = panel
        return panel
    }
}
