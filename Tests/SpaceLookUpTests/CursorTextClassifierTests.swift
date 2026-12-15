import XCTest
@testable import SpaceLookUp

final class CursorTextClassifierTests: XCTestCase {
    func testRegularStaticTextClassifiesAsRegularText() {
        let chain = [
            CursorNodeInfo(role: "AXStaticText"),
            CursorNodeInfo(role: "AXGroup"),
            CursorNodeInfo(role: "AXWebArea")
        ]

        XCTAssertEqual(CursorTextClassifier.classify(cursorChain: chain), .regularText)
    }

    func testImageNodeClassifiesAsLiveImageText() {
        let chain = [
            CursorNodeInfo(role: "AXImage"),
            CursorNodeInfo(role: "AXGroup"),
            CursorNodeInfo(role: "AXWebArea")
        ]

        XCTAssertEqual(CursorTextClassifier.classify(cursorChain: chain), .liveImageText)
    }

    func testTextInsideImageAncestorClassifiesAsLiveImageText() {
        let chain = [
            CursorNodeInfo(role: "AXStaticText", hasSelectedText: true),
            CursorNodeInfo(role: "AXImage")
        ]

        XCTAssertEqual(CursorTextClassifier.classify(cursorChain: chain), .liveImageText)
    }

    func testVisionKitOverlayIdentifierClassifiesAsLiveImageText() {
        let chain = [
            CursorNodeInfo(role: "AXGroup", identifier: "VKCImageAnalysisOverlayView")
        ]

        XCTAssertEqual(CursorTextClassifier.classify(cursorChain: chain), .liveImageText)
    }

    func testUnknownNodeWithSelectedTextClassifiesAsLiveImageText() {
        let chain = [
            CursorNodeInfo(role: "AXUnknown")
        ]

        XCTAssertEqual(
            CursorTextClassifier.classify(cursorChain: chain, focusedNodeHasSelectedText: true),
            .liveImageText
        )
    }

    func testLookUpMenuMatcherMatchesLocalizedQuotedAndPlainItems() {
        XCTAssertTrue(LookUpMenuMatcher.isLookUpMenuItem(title: "Look Up “彼女”"))
        XCTAssertTrue(LookUpMenuMatcher.isLookUpMenuItem(title: "Look Up \"hello\""))
        XCTAssertTrue(LookUpMenuMatcher.isLookUpMenuItem(title: "Look Up"))
        XCTAssertFalse(LookUpMenuMatcher.isLookUpMenuItem(title: "Copy"))
        XCTAssertFalse(LookUpMenuMatcher.isLookUpMenuItem(title: "Search with Google"))
    }

    @MainActor
    func testKeyboardLayoutResolverFindsKeyCodeForD() {
        let keyCode = KeyboardLayoutResolver.keyCode(for: "d")
        XCTAssertNotNil(keyCode)
        if let keyCode {
            XCTAssertLessThan(keyCode, 128)
        }
    }
}
