import Carbon
import CoreGraphics
import Foundation

/// Represents a customizable global keyboard shortcut for toggling SpaceLookUp ON/OFF.
public struct ToggleShortcut: Codable, Equatable, Sendable {
    public static let relevantModifiers: CGEventFlags = [
        .maskCommand,
        .maskControl,
        .maskAlternate,
        .maskShift
    ]

    public static let defaultShortcut = ToggleShortcut(
        keyCode: UInt16(kVK_Space),
        modifiers: CGEventFlags.maskAlternate.rawValue
    )

    private static let defaultsKey = "SpaceLookUp.toggleShortcut"

    public let keyCode: UInt16
    public let modifiers: UInt64

    public init(keyCode: UInt16, modifiers: UInt64) {
        self.keyCode = keyCode
        self.modifiers = CGEventFlags(rawValue: modifiers).intersection(Self.relevantModifiers).rawValue
    }

    public var cgModifiers: CGEventFlags {
        CGEventFlags(rawValue: modifiers).intersection(Self.relevantModifiers)
    }

    public func matches(keyCode: Int64, flags: CGEventFlags) -> Bool {
        Int64(self.keyCode) == keyCode && flags.intersection(Self.relevantModifiers) == cgModifiers
    }

    @MainActor
    public var displayString: String {
        var result = ""
        let flags = cgModifiers
        if flags.contains(.maskControl) { result += "⌃" }
        if flags.contains(.maskAlternate) { result += "⌥" }
        if flags.contains(.maskShift) { result += "⇧" }
        if flags.contains(.maskCommand) { result += "⌘" }
        result += Self.keyName(for: keyCode)
        return result
    }

    public static func load() -> ToggleShortcut {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey),
              let decoded = try? JSONDecoder().decode(ToggleShortcut.self, from: data) else {
            return .defaultShortcut
        }
        return decoded
    }

    public func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
    }

    @MainActor
    public static func keyName(for keyCode: UInt16) -> String {
        switch Int(keyCode) {
        case kVK_Space: return "Space"
        case kVK_Return: return "Return"
        case kVK_Tab: return "Tab"
        case kVK_Delete: return "Delete"
        case kVK_ForwardDelete: return "FwdDel"
        case kVK_Escape: return "Esc"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        case kVK_F1: return "F1"
        case kVK_F2: return "F2"
        case kVK_F3: return "F3"
        case kVK_F4: return "F4"
        case kVK_F5: return "F5"
        case kVK_F6: return "F6"
        case kVK_F7: return "F7"
        case kVK_F8: return "F8"
        case kVK_F9: return "F9"
        case kVK_F10: return "F10"
        case kVK_F11: return "F11"
        case kVK_F12: return "F12"
        default:
            if let char = characterForKeyCode(keyCode) {
                return char.uppercased()
            }
            return "Key(\(keyCode))"
        }
    }

    @MainActor
    private static func characterForKeyCode(_ keyCode: UInt16) -> String? {
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue()
                ?? TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue(),
              let dataPtr = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else {
            return nil
        }

        let layoutData = Unmanaged<CFData>.fromOpaque(dataPtr).takeUnretainedValue() as Data
        let keyboardType = UInt32(LMGetKbdType())

        return layoutData.withUnsafeBytes { rawBuffer -> String? in
            guard let layoutPtr = rawBuffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else {
                return nil
            }
            var deadKeyState: UInt32 = 0
            var chars = [UniChar](repeating: 0, count: 4)
            var actualLength = 0
            let status = UCKeyTranslate(
                layoutPtr,
                keyCode,
                UInt16(kUCKeyActionDisplay),
                0,
                keyboardType,
                OptionBits(kUCKeyTranslateNoDeadKeysBit),
                &deadKeyState,
                chars.count,
                &actualLength,
                &chars
            )
            guard status == noErr, actualLength > 0 else { return nil }
            let str = String(utf16CodeUnits: chars, count: actualLength).trimmingCharacters(in: .whitespacesAndNewlines)
            return str.isEmpty ? nil : str
        }
    }
}
