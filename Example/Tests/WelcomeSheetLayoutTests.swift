import UIKit
import XCTest
@testable import WelcomeKit

/// Exercises the floating sheet's sizing policy for supplied window shapes, without presenting it.
final class WelcomeSheetLayoutTests: XCTestCase {

    func testSmallPortraitWindowsLeaveRoomAroundTheSheet() {
        // A small portrait window keeps the sheet stacked, at the default width.
        let layout = sheetLayout(window: CGSize(width: 669, height: 951))
        XCTAssertFalse(layout.isWide)
        XCTAssertEqual(width(of: layout), 540)

        // Tall pages are capped at 80% of the space the window can offer, and scroll instead.
        XCTAssertEqual(layout.size(width: 540, fittingHeight: 2000).height, floor((951 - 32) * 0.8))
    }

    func testAccessibilityTextAndHostSizesKeepTheFullSheetInSmallWindows() {
        let window = CGSize(width: 669, height: 951)
        for layout in [sheetLayout(window: window, accessibilityText: true),
                       sheetLayout(window: window, hostSize: true)] {
            // The content's full width, limited only by the space the window can offer.
            XCTAssertEqual(width(of: layout), 669 - 32)
            XCTAssertEqual(layout.size(width: 637, fittingHeight: 2000).height, 2000)
        }
    }

    func testLargerWindowsFitTheContentWidthAndTallestPage() {
        // A larger window fits the content and its margins, and grows to the tallest page.
        let layout = sheetLayout(window: CGSize(width: 820, height: 1180))
        XCTAssertFalse(layout.isWide)
        XCTAssertEqual(width(of: layout), 600 + 64)
        XCTAssertEqual(layout.size(width: 664, fittingHeight: 900).height, 900)

        // Short pages never shrink the sheet below the system's default.
        XCTAssertEqual(layout.size(width: 664, fittingHeight: 100).height, WelcomeSheetLayout.defaultSize.height)
    }

    func testShortWindowsGoWideUnlessTheHostChoseASize() {
        // A window shorter than 800 points puts the pages side by side in a fixed-width sheet.
        let window = CGSize(width: 820, height: 700)
        let wide = sheetLayout(window: window)
        XCTAssertTrue(wide.isWide)
        XCTAssertEqual(width(of: wide), 736)

        // Side-by-side pages are short, so the sheet fits them without the default minimum.
        XCTAssertEqual(wide.size(width: 736, fittingHeight: 400).height, 400)

        // A host-chosen size keeps the stacked layout at the content's width instead.
        let hostSized = sheetLayout(window: window, hostSize: true)
        XCTAssertFalse(hostSized.isWide)
        XCTAssertEqual(width(of: hostSized), 664)
    }

    func testOnlyStackedSheetsOnLargeScreensUseRoomyMargins() {
        // A stacked sheet on a large screen sets its content further in from its edges.
        XCTAssertEqual(sheetLayout(window: CGSize(width: 820, height: 1180)).pageMargins, .roomySheet)

        // Sheets that need their room for content keep the standard margins: wide, small portrait,
        // at accessibility text sizes, sized by the host, or covering the screen.
        XCTAssertEqual(sheetLayout(window: CGSize(width: 820, height: 700)).pageMargins, .standard)
        XCTAssertEqual(sheetLayout(window: CGSize(width: 669, height: 951)).pageMargins, .standard)
        XCTAssertEqual(sheetLayout(window: CGSize(width: 820, height: 1180), accessibilityText: true).pageMargins, .standard)
        XCTAssertEqual(sheetLayout(window: CGSize(width: 820, height: 1180), hostSize: true).pageMargins, .standard)
        XCTAssertEqual(WelcomeSheetLayout(space: nil).pageMargins, .standard)
    }

    func testFullScreenFlowsUseTheContentSizeWithoutAWindowToFit() {
        // Covering the screen, or before presentation, there's no window space to fit or to go wide in.
        let layout = WelcomeSheetLayout(space: nil)
        XCTAssertFalse(layout.isWide)
        XCTAssertFalse(layout.hasHostPreferredContentSize)
        XCTAssertFalse(layout.usesAccessibilityText)

        // The measured size is the content and its margins, at least the default, without a cap.
        XCTAssertEqual(width(of: layout), 664)
        XCTAssertEqual(layout.size(width: 664, fittingHeight: 2000).height, 2000)
    }

    func testNarrowWindowsClampTheWidthToTheAvailableSpace() {
        XCTAssertEqual(width(of: sheetLayout(window: CGSize(width: 500, height: 951))), 500 - 32)
    }

    func testFrameStaysVerticallyCenteredDespiteAnUnevenSafeArea() {
        // A landscape phone window with a home indicator below and nothing above, like an iPhone Air.
        let bounds = CGRect(x: 0, y: 0, width: 956, height: 440)
        let space = WelcomeSheetLayout.Space(bounds: bounds,
                                             safeBounds: bounds.inset(by: UIEdgeInsets(top: 0, left: 62, bottom: 21, right: 62)))

        // A tall sheet ends just above the home indicator and reaches as far toward the top, centered.
        let frame = space.frame(for: CGSize(width: 700, height: 2000))
        XCTAssertEqual(frame.midY, bounds.midY)
        XCTAssertEqual(frame.minY, 21)
        XCTAssertEqual(bounds.maxY - frame.maxY, 21)
        XCTAssertEqual(frame.midX, bounds.midX)

        // Sideways, the sheet keeps the usual margin within the safe area.
        XCTAssertEqual(space.availableBounds.minX, 62 + WelcomeSheetLayout.screenMargin)

        // An oversized request fills the available space.
        XCTAssertEqual(space.frame(for: CGSize(width: 2000, height: 2000)), space.availableBounds)
    }

    func testFrameShiftsSidewaysOnlyAsFarAsAnUnevenSafeAreaRequires() {
        // A wide window whose safe area is inset only on the left.
        let bounds = CGRect(x: 0, y: 0, width: 1000, height: 800)
        let space = WelcomeSheetLayout.Space(bounds: bounds,
                                             safeBounds: bounds.inset(by: UIEdgeInsets(top: 0, left: 300, bottom: 0, right: 0)))

        // The default size moves right just enough to clear the inset, and stays centered vertically.
        let fallback = space.frame(for: .zero)
        XCTAssertEqual(fallback.size, WelcomeSheetLayout.defaultSize)
        XCTAssertEqual(fallback.minX, 300 + WelcomeSheetLayout.screenMargin)
        XCTAssertEqual(fallback.midY, bounds.midY)
    }

    // MARK: - Fixtures

    private func sheetLayout(window: CGSize, accessibilityText: Bool = false,
                             hostSize: Bool = false) -> WelcomeSheetLayout {
        let bounds = CGRect(origin: .zero, size: window)
        return WelcomeSheetLayout(space: .init(bounds: bounds, safeBounds: bounds),
                                  hasHostPreferredContentSize: hostSize,
                                  contentSizeCategory: accessibilityText ? .accessibilityMedium : .large)
    }

    /// The width for a 600-point content column with the page's 32-point margins.
    private func width(of layout: WelcomeSheetLayout) -> CGFloat {
        layout.width(forContentWidth: 600, horizontalMargin: 32)
    }
}
