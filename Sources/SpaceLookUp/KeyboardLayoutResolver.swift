import Carbon
import CoreGraphics
import Foundation

/// Resolves physical virtual key codes for characters based on the user's
/// currently active macOS keyboard layout (e.g., QWERTY, Canary, Colemak, Dvorak).
/// Must be called on the main thread because Carbon TIS APIs are main-thread only.
@MainActor
public enum KeyboardLayoutResolver {
    public static func currentLayoutName() -> String? {
        guard let source = currentASCIILayoutSource(),
              let namePtr = TISGetInputSourceProperty(source, kTISPropertyLocalizedName) else {
            return nil
        }
        return Unmanaged<CFString>.fromOpaque(namePtr).takeUnretainedValue() as String
    }

    public static func keyCode(for character: String) -> CGKeyCode? {
        let target = character.lowercased()
        guard !target.isEmpty,
              let source = currentASCIILayoutSource(),
              let dataPtr = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else {
            return nil
        }

        let layoutData = Unmanaged<CFData>.fromOpaque(dataPtr).takeUnretainedValue() as Data
        let keyboardType = UInt32(LMGetKbdType())

        return layoutData.withUnsafeBytes { rawBuffer -> CGKeyCode? in
            guard let layoutPtr = rawBuffer.baseAddress?.assumingMemoryBound(to: UCKeyboardLayout.self) else {
                return nil
            }

            for code in UInt16(0)..<UInt16(128) {
                var deadKeyState: UInt32 = 0
                var chars = [UniChar](repeating: 0, count: 4)
                var actualLength = 0

                let status = UCKeyTranslate(
                    layoutPtr,
                    code,
                    UInt16(kUCKeyActionDisplay),
                    0,
                    keyboardType,
                    OptionBits(kUCKeyTranslateNoDeadKeysBit),
                    &deadKeyState,
                    chars.count,
                    &actualLength,
                    &chars
                )

                if status == noErr, actualLength > 0 {
                    let output = String(utf16CodeUnits: chars, count: actualLength).lowercased()
                    if output == target {
                        return CGKeyCode(code)
                    }
                }
            }

            return nil
        }
    }

    private static func currentASCIILayoutSource() -> TISInputSource? {
        if let asciiSource = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue() {
            return asciiSource
        }
        return TISCopyCurrentKeyboardLayoutInputSource()?.takeRetainedValue()
    }
}
