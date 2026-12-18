import XCTest
@testable import SpaceLookUp

final class SpaceLookUpTests: XCTestCase {
    @MainActor
    func testResolvesKeyCodeForD() {
        let keyCode = KeyboardLayoutResolver.keyCode(for: "d")
        XCTAssertNotNil(keyCode)
        if let keyCode {
            XCTAssertLessThan(keyCode, 128)
        }
    }

    @MainActor
    func testResolvesCurrentLayoutName() {
        let name = KeyboardLayoutResolver.currentLayoutName()
        XCTAssertNotNil(name)
        XCTAssertFalse(name?.isEmpty ?? true)
    }

    func testLongestMatchStepsDownFrom10To1AndPicksLongestHit() {
        let dictionary: Set<String> = ["絶頂", "絶", "プロローグ", "先輩"]
        var checkedOrder: [String] = []

        let hit = LongestMatchDictionaryLookup.findLongestMatch(
            in: "絶頂一万、潮吹き五万、参った",
            maxLength: 10
        ) { candidate in
            checkedOrder.append(candidate)
            return dictionary.contains(candidate)
        }

        XCTAssertEqual(hit, "絶頂")
        XCTAssertEqual(checkedOrder.first?.count, 10)
        XCTAssertEqual(checkedOrder.last, "絶頂")
    }

    func testLongestMatchFindsKatakanaWordBeforeTrailingPunctuation() {
        let dictionary: Set<String> = ["プロローグ"]
        let hit = LongestMatchDictionaryLookup.findLongestMatch(
            in: "プロローグ）次へ",
            maxLength: 10
        ) { dictionary.contains($0) }

        XCTAssertEqual(hit, "プロローグ")
    }

    func testLongestMatchReturnsNilWhenNoPrefixHits() {
        let hit = LongestMatchDictionaryLookup.findLongestMatch(
            in: "xyzabc",
            maxLength: 10
        ) { _ in false }

        XCTAssertNil(hit)
    }

    @MainActor
    func testToggleShortcutMatchesAndFormatsDisplayString() {
        let defaultShortcut = ToggleShortcut.defaultShortcut
        XCTAssertEqual(defaultShortcut.displayString, "⌥Space")
        XCTAssertTrue(defaultShortcut.matches(keyCode: 49, flags: .maskAlternate))
        XCTAssertFalse(defaultShortcut.matches(keyCode: 49, flags: [.maskAlternate, .maskCommand]))

        let custom = ToggleShortcut(
            keyCode: 49,
            modifiers: CGEventFlags([.maskCommand, .maskAlternate]).rawValue
        )
        XCTAssertEqual(custom.displayString, "⌥⌘Space")
        XCTAssertTrue(custom.matches(keyCode: 49, flags: [.maskCommand, .maskAlternate]))
    }

    func testAlphanumericKeyClassifierDetectsLettersAndNumbers() {
        XCTAssertTrue(AlphanumericKeyClassifier.isLetterOrNumber(characters: "a"))
        XCTAssertTrue(AlphanumericKeyClassifier.isLetterOrNumber(characters: "Z"))
        XCTAssertTrue(AlphanumericKeyClassifier.isLetterOrNumber(characters: "0"))
        XCTAssertTrue(AlphanumericKeyClassifier.isLetterOrNumber(characters: "9"))
        XCTAssertFalse(AlphanumericKeyClassifier.isLetterOrNumber(characters: " "))
        XCTAssertFalse(AlphanumericKeyClassifier.isLetterOrNumber(characters: "\r"))
        XCTAssertFalse(AlphanumericKeyClassifier.isLetterOrNumber(characters: ","))
        XCTAssertFalse(AlphanumericKeyClassifier.isLetterOrNumber(characters: ""))
    }
}
