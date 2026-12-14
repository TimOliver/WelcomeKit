import XCTest
import UIKit
@testable import WelcomeKit

/// Exercises physical screen shapes directly, without requiring a particular simulator orientation.
@MainActor
final class WelcomeControlsLayoutTests: XCTestCase {

    func testCompactRowsClearBothCameraCornersWithoutReservingASideMargin() {
        // A landscape screen with the camera near its top-left corner, inside an 84 by 82 reserved corner.
        let bounds = CGRect(x: 0, y: 0, width: 678, height: 466)
        let topCamera = CGRect(x: 29.333, y: 29.333, width: 37, height: 37)
        let topCorner = CGRect(x: 0, y: 0, width: 84, height: 82)

        for atTop in [true, false] {
            // Keep the camera top left, or rotate it to bottom right, with the bar's strip on its side.
            let camera = atTop ? topCamera : rotated(topCamera, in: bounds)
            let corner = atTop ? topCorner : rotated(topCorner, in: bounds)
            let insets = UIEdgeInsets(top: 0, left: atTop ? 84 : 0,
                                      bottom: 34, right: atTop ? 0 : 84)
            let strip = CGRect(x: atTop ? 0 : 594, y: 0, width: 84, height: 432)
            let layout = measure(bounds: bounds, safeAreaInsets: insets, compact: true,
                                 strip: strip, occlusions: [camera, corner])

            // The bar follows the camera's edge, as tall as its corner, and the page needs no side margin.
            XCTAssertEqual(layout.isAtTop, atTop)
            XCTAssertEqual(layout.background.height, 82, accuracy: 0.001)
            XCTAssertEqual(layout.contentInsets.left, 0)
            XCTAssertEqual(layout.contentInsets.right, 0)
            XCTAssertNil(layout.navigationRowTop)
            XCTAssertFalse(layout.hasVerticalGutter)

            // Pages show the bar's background as content passes its inner edge.
            XCTAssertEqual(layout.headerBottom, atTop ? layout.background.maxY : nil)
            XCTAssertEqual(layout.footerTop, atTop ? nil : layout.background.minY)
            XCTAssertEqual(layout.footerContentBottom,
                           atTop ? nil : min(layout.controls.progress.minY, layout.controls.primary.minY))

            // The usable page area avoids the camera, its corner, and the bar's background.
            let usable = bounds.inset(by: layout.contentInsets)
            XCTAssertFalse(usable.intersects(camera))
            XCTAssertFalse(usable.intersects(corner))
            XCTAssertFalse(usable.intersects(layout.background))

            // Every control stays on screen, centered on the camera's height without overlapping it.
            for frame in controlFrames(layout) {
                XCTAssertTrue(bounds.contains(frame))
                XCTAssertFalse(frame.intersects(camera))
                XCTAssertEqual(frame.midY, camera.midY, accuracy: 0.001)
            }

            // The bar meets the camera's screen edge, 16 points from the camera and 32 from the far edge.
            if atTop {
                XCTAssertEqual(layout.background.minY, bounds.minY)
                XCTAssertEqual(layout.controls.back.minX - camera.maxX, 16, accuracy: 0.001)
                XCTAssertEqual(bounds.maxX - layout.controls.primary.maxX, 32, accuracy: 0.001)
            } else {
                XCTAssertEqual(layout.background.maxY, bounds.maxY)
                XCTAssertEqual(layout.controls.back.minX - bounds.minX, 32, accuracy: 0.001)
                XCTAssertEqual(camera.minX - layout.controls.primary.maxX, 16, accuracy: 0.001)
            }
        }
    }

    func testCompactRightToLeftLayoutKeepsTheCameraGapOnItsPhysicalSide() {
        // A landscape screen with the camera in its top-left corner, above the system bar's left strip.
        let bounds = CGRect(x: 0, y: 0, width: 678, height: 466)
        let camera = CGRect(x: 29.333, y: 29.333, width: 37, height: 37)
        let corner = CGRect(x: 0, y: 0, width: 84, height: 82)
        let insets = UIEdgeInsets(top: 0, left: 84, bottom: 34, right: 0)
        let strip = CGRect(x: 0, y: 0, width: 84, height: 432)

        // Lay out the same compact row in each reading direction.
        let leftToRight = measure(bounds: bounds, safeAreaInsets: insets, compact: true,
                                  strip: strip, occlusions: [camera, corner])
        let rightToLeft = measure(bounds: bounds, safeAreaInsets: insets, compact: true,
                                  rightToLeft: true, strip: strip, occlusions: [camera, corner])

        // Back and Skip swap sides for a right-to-left interface.
        XCTAssertLessThan(leftToRight.controls.back.maxX, leftToRight.controls.skip.minX)
        XCTAssertGreaterThan(rightToLeft.controls.back.minX, rightToLeft.controls.skip.maxX)

        // The 16-point gap stays beside the camera, now by the primary button, and nothing changes size.
        XCTAssertEqual(rightToLeft.controls.primary.minX - camera.maxX, 16, accuracy: 0.001)
        XCTAssertEqual(bounds.maxX - rightToLeft.controls.back.maxX, 32, accuracy: 0.001)
        XCTAssertEqual(rightToLeft.controls.primary.width, leftToRight.controls.primary.width)
        XCTAssertEqual(rightToLeft.background, leftToRight.background)
        XCTAssertEqual(rightToLeft.contentInsets, leftToRight.contentInsets)

        // Every mirrored control stays on screen and clear of the camera.
        for frame in controlFrames(rightToLeft) {
            XCTAssertTrue(bounds.contains(frame))
            XCTAssertFalse(frame.intersects(camera))
        }
    }

    func testPortraitGutterAlignsBackWithPrimaryAndClearsSystemContent() {
        // A portrait screen whose system bar runs down the right, with the camera above its status items.
        let bounds = CGRect(x: 0, y: 0, width: 466, height: 678)
        let camera = CGRect(x: 400, y: 28, width: 38, height: 38)
        let status = CGRect(x: 382, y: 100, width: 84, height: 100)
        let layout = measure(bounds: bounds,
                             safeAreaInsets: UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 84),
                             compact: false, strip: CGRect(x: 382, y: 0, width: 84, height: 644),
                             occlusions: [camera, status])

        // Back and Skip share the camera's column: Skip below the status items, Back level with the primary.
        XCTAssertTrue(layout.hasVerticalGutter)
        XCTAssertEqual(layout.controls.back.midX, camera.midX)
        XCTAssertEqual(layout.controls.skip.midX, camera.midX)
        XCTAssertEqual(layout.controls.skip.minY, status.maxY + 8)
        XCTAssertEqual(layout.controls.back.midY, layout.controls.primary.midY)

        // The primary button leaves clearance for the home indicator even while it is hidden.
        XCTAssertEqual(bounds.maxY - layout.controls.primary.maxY, 24)
        XCTAssertEqual(layout.navigationRowTop, 0)
        XCTAssertEqual(layout.contentInsets.top, 8)
        XCTAssertEqual(bounds.maxX - layout.contentInsets.right, layout.controls.back.minX)

        // Neither navigation button overlaps the system's content.
        for frame in [layout.controls.back, layout.controls.skip] {
            XCTAssertFalse(frame.intersects(camera))
            XCTAssertFalse(frame.intersects(status))
        }
    }

    func testGutterOnTheLeftMovesThePageEdgeToTheRightOfItsColumn() {
        // The same portrait screen with its system bar, camera, and status items down the left edge.
        let bounds = CGRect(x: 0, y: 0, width: 466, height: 678)
        let camera = CGRect(x: 28, y: 28, width: 38, height: 38)
        let status = CGRect(x: 0, y: 100, width: 84, height: 100)
        let layout = measure(bounds: bounds,
                             safeAreaInsets: UIEdgeInsets(top: 0, left: 84, bottom: 34, right: 0),
                             compact: false, strip: CGRect(x: 0, y: 0, width: 84, height: 644),
                             occlusions: [camera, status])

        // Back and Skip share the camera's column, and the page begins where that column ends,
        // leaving the right edge at the screen's.
        XCTAssertTrue(layout.hasVerticalGutter)
        XCTAssertEqual(layout.controls.back.midX, camera.midX)
        XCTAssertEqual(layout.controls.skip.midX, camera.midX)
        XCTAssertEqual(layout.contentInsets.left, layout.controls.back.maxX)
        XCTAssertEqual(layout.contentInsets.right, 0)

        // Without any cutouts reported, the buttons center in the gutter, just below the safe top.
        let plain = measure(bounds: bounds,
                            safeAreaInsets: UIEdgeInsets(top: 0, left: 84, bottom: 34, right: 0),
                            compact: false, strip: CGRect(x: 0, y: 0, width: 84, height: 644))
        XCTAssertEqual(plain.controls.back.midX, 42)
        XCTAssertEqual(plain.controls.skip.midX, 42)
        XCTAssertEqual(plain.controls.skip.minY, 8)
    }

    func testStandardMarginsPreserveHomeIndicatorAndSquareScreenSpacing() {
        // A portrait phone screen, measured with square bottom corners and with a home indicator.
        let bounds = CGRect(x: 0, y: 0, width: 390, height: 844)

        for bottomInset: CGFloat in [0, 34] {
            // Lay out the standard rows in each reading direction.
            let insets = UIEdgeInsets(top: 44, left: 0, bottom: bottomInset, right: 0)
            let layout = measure(bounds: bounds, safeAreaInsets: insets, compact: false)
            let rtl = measure(bounds: bounds, safeAreaInsets: insets, compact: false, rightToLeft: true)

            // A home indicator's zone serves as the margin, at least 24 points; a square screen uses 16 points.
            let bottomMargin: CGFloat = bottomInset == 0 ? 16 : max(bottomInset, 24)
            XCTAssertEqual(bounds.maxY - layout.controls.primary.maxY, bottomMargin)

            // Sheet measurement relies on these clearances: the row and an 8-point gap above the
            // page; the primary button, 4-point gap, indicator, and 8-point gap below it.
            XCTAssertEqual(layout.contentInsets.top, 44 + 44 + 8)
            XCTAssertEqual(layout.contentInsets.bottom, bottomMargin + 56 + 4 + 26 + 8)
            XCTAssertEqual(layout.navigationRowTop, 44)

            // The primary button keeps 24-point side margins; Back and Skip mirror 16 points from the edges.
            XCTAssertEqual(layout.controls.primary.minX, 24)
            XCTAssertEqual(bounds.maxX - layout.controls.primary.maxX, 24)
            XCTAssertEqual(layout.controls.back.minX, 16)
            XCTAssertEqual(bounds.maxX - rtl.controls.back.maxX, 16)
            XCTAssertEqual(layout.controls.skip.minX, bounds.maxX - rtl.controls.skip.maxX)

            // Mirroring moves neither the page nor the primary button, with no gutter or sliding indicator.
            XCTAssertEqual(layout.contentInsets, rtl.contentInsets)
            XCTAssertEqual(layout.controls.primary, rtl.controls.primary)
            XCTAssertNil(layout.controls.progressWithoutBack)
            XCTAssertFalse(layout.hasVerticalGutter)
        }

        // A sheet moves Back and the primary button's bottom margin inside its 24-point rounded corners.
        let sheet = measure(bounds: bounds, safeAreaInsets: .zero, compact: false, sheet: true)
        XCTAssertEqual(sheet.controls.back.minX, 24)
        XCTAssertEqual(sheet.controls.back.minY, 24)
        XCTAssertEqual(bounds.maxY - sheet.controls.primary.maxY, 24)
    }

    func testCompactRowInASheetKeepsTheCornerInsetFromItsEdges() throws {
        // A landscape sheet, which has no safe area or camera of its own.
        let bounds = CGRect(x: 0, y: 0, width: 800, height: 366)
        let layout = measure(bounds: bounds, safeAreaInsets: .zero, compact: true, sheet: true)
        let rtl = measure(bounds: bounds, safeAreaInsets: .zero, compact: true, sheet: true, rightToLeft: true)

        // The row sits 16 points from the bottom, and the 24-point corner inset from both sides.
        XCTAssertEqual(bounds.maxY - layout.controls.primary.maxY, 16)
        XCTAssertEqual(layout.controls.back.minX, 24)
        XCTAssertEqual(bounds.maxX - layout.controls.primary.maxX, 24)
        XCTAssertEqual(bounds.maxX - rtl.controls.back.maxX, 24)

        // Every control still shares one row along the bottom.
        for frame in controlFrames(layout) {
            XCTAssertEqual(frame.midY, layout.controls.primary.midY, accuracy: 0.001)
        }

        // The background leaves the same gap above the row, so the controls sit centered in it.
        XCTAssertEqual(layout.controls.primary.minY - layout.background.minY, 16)

        // The page area moves 8 points down from the rounded top, keeping its height by ending 8
        // points into the empty space above the row, still clear of the controls.
        XCTAssertEqual(layout.contentInsets.top, 16)
        XCTAssertEqual(bounds.maxY - layout.contentInsets.bottom, layout.background.minY + 4)
        XCTAssertLessThan(bounds.maxY - layout.contentInsets.bottom, layout.controls.primary.minY)

        // Without Back, the first dot sits centered where Back was.
        let withoutBack = try XCTUnwrap(layout.controls.progressWithoutBack)
        XCTAssertEqual(withoutBack.minX + 16 + 4, layout.controls.back.midX)
    }

    func testCompactPrimaryWidensForItsTitleWithoutCrowdingTheRow() {
        // A landscape screen without a camera, where a third of the row is 226 points.
        let bounds = CGRect(x: 0, y: 0, width: 678, height: 466)
        let insets = UIEdgeInsets(top: 0, left: 0, bottom: 21, right: 0)

        // A short title keeps the usual third of the row.
        let usual = measure(bounds: bounds, safeAreaInsets: insets, compact: true, primaryWidth: 150)
        XCTAssertEqual(usual.controls.primary.width, 226)

        // A title too wide for a third, as at large text sizes, widens the button to fit on one line.
        let wide = measure(bounds: bounds, safeAreaInsets: insets, compact: true, primaryWidth: 300)
        XCTAssertEqual(wide.controls.primary.width, 300)
        XCTAssertEqual(wide.controls.primary.maxX, usual.controls.primary.maxX)

        // An even wider title stops at the room left beside Skip, which stays clear of the dots.
        let widest = measure(bounds: bounds, safeAreaInsets: insets, compact: true, primaryWidth: 1000)
        XCTAssertLessThan(widest.controls.primary.width, 1000)
        XCTAssertGreaterThanOrEqual(widest.controls.skip.minX - widest.controls.progress.maxX, 16 - 0.001)
        XCTAssertEqual(widest.controls.primary.minX - widest.controls.skip.maxX, 12, accuracy: 0.001)
    }

    /// Use the space inside the safe area, keeping the full title when it fits exactly.
    func testCompactSkipChangesAtTheAvailableWidthBoundary() {
        // The fixture needs 420 points including both margins, the gaps and a 120-point primary button.
        let bounds = CGRect(x: 0, y: 0, width: 440, height: 320)
        let exact = measure(bounds: bounds, safeAreaInsets: UIEdgeInsets(top: 0, left: 20, bottom: 0, right: 0),
                            compact: true).controls
        XCTAssertFalse(exact.showsSkipIcon)
        XCTAssertEqual(exact.skip.width, 68)
        XCTAssertEqual(exact.primary.width, 120)
        XCTAssertEqual(exact.skip.minX - exact.progress.maxX, 16)

        let tighter = measure(bounds: bounds, safeAreaInsets: UIEdgeInsets(top: 0, left: 21, bottom: 0, right: 0),
                              compact: true).controls
        XCTAssertTrue(tighter.showsSkipIcon)
        XCTAssertEqual(tighter.skip.width, 44)
        XCTAssertEqual(tighter.progress.width, exact.progress.width)
        XCTAssertGreaterThanOrEqual(tighter.skip.minX - tighter.progress.maxX, 16)
    }

    /// The compact bar must keep Skip clear of the dots without losing its spoken title or action.
    func testCompactSkipUsesChevronOnlyWhileTheTitleCrowdsTheIndicator() throws {
        let title = "Überspringen"
        let controls = WelcomeControlsView(numberOfPages: 12, appearance: WelcomeAppearance(),
                                           strings: WelcomeStrings(skip: title), animatesEntrance: false)
        let skip: UIButton = try find("welcome.skip", in: controls)
        let dots: UIPageControl = try find("welcome.progress", in: controls)
        var skips = 0
        controls.onSkip = { skips += 1 }
        controls.update(pagePosition: 1, displayedPage: 1, isAnimatingPageChange: false, isEnabled: true)

        for rtl in [false, true] {
            // Measure twice at the same narrow width to catch feedback from the icon's smaller size.
            for width: CGFloat in [800, 568, 568, 400, 800] {
                controls.frame = CGRect(x: 0, y: 0, width: width, height: 320)
                let environment = WelcomeControlsLayout.Environment(bounds: controls.bounds, safeAreaInsets: .zero,
                                                                     isCompact: true, isSheet: false, isRightToLeft: rtl)
                let frames = controls.applyLayout(in: environment).controls
                let gap = rtl ? dots.frame.minX - skip.frame.maxX : skip.frame.minX - dots.frame.maxX
                XCTAssertGreaterThanOrEqual(gap, 15.99)
                XCTAssertGreaterThanOrEqual(frames.primary.width, 120)
                XCTAssertGreaterThanOrEqual(skip.bounds.width, 44)
                XCTAssertGreaterThan(dots.bounds.width, 0)
                XCTAssertEqual(skip.accessibilityLabel, title)
                XCTAssertEqual(skip.largeContentTitle, title)
                if width == 800 {
                    XCTAssertEqual(skip.configuration?.title, title)
                    XCTAssertNil(skip.configuration?.image)
                } else {
                    XCTAssertNil(skip.configuration?.title)
                    XCTAssertEqual(skip.configuration?.image, UIImage(systemName: "chevron.forward.2"))
                    skip.sendActions(for: .touchUpInside)
                }
            }
        }
        XCTAssertEqual(skips, 6)
    }

    func testPhoneNavigationButtonsFollowTheRootLayoutMargins() {
        // The Air's navigation bar uses 20-point margins. Smaller phones use 16.
        let view = UIView(frame: CGRect(x: 0, y: 0, width: 420, height: 912))
        let traits = UITraitCollection(userInterfaceIdiom: .phone)
        let controls = WelcomeControlsView(numberOfPages: 3, appearance: WelcomeAppearance(),
                                           strings: WelcomeStrings(), animatesEntrance: false)
        for margin: CGFloat in [20, 16] {
            view.layoutMargins = UIEdgeInsets(top: 0, left: margin, bottom: 0, right: margin)
            let environment = WelcomeControlsLayout.Environment(view: view, traits: traits, isSheet: false)
            let frames = controls.measure(in: environment).controls
            XCTAssertEqual(frames.back.minX, margin)
            XCTAssertEqual(view.bounds.maxX - frames.skip.maxX, margin)
            XCTAssertEqual(frames.primary.minX, 24)
        }
    }

    /// A Duo split-screen pane can have rounded corners with no status bar above it.
    func testSplitScreenNavigationClearsTheTopEdgeWithoutAStatusBar() {
        let bounds = CGRect(x: 0, y: 0, width: 469, height: 669)
        for top: CGFloat in [0, 20, 44] {
            let insets = UIEdgeInsets(top: top, left: 0, bottom: 34, right: 0)
            let layout = measure(bounds: bounds, safeAreaInsets: insets, compact: false)

            // The safe area counts toward the margin, and the page follows the row.
            XCTAssertEqual(layout.controls.back.minY, max(20, top))
            XCTAssertEqual(layout.controls.skip.minY, layout.controls.back.minY)
            XCTAssertEqual(layout.contentInsets.top, layout.controls.back.maxY + 8)
        }
    }

    func testTopRowClearsTheWindowControlsInTheirPhysicalCorner() {
        // A narrow iPad window, as in split screen, with its traffic lights in the top-left corner.
        let bounds = CGRect(x: 0, y: 0, width: 375, height: 800)
        let insets = UIEdgeInsets(top: 24, left: 0, bottom: 20, right: 0)
        let windowControls = UIEdgeInsets(top: 24, left: 90, bottom: 20, right: 0)

        // Back moves in 24 points beyond the window's controls, staying level with Skip.
        let leftToRight = measure(bounds: bounds, safeAreaInsets: insets, compact: false,
                                  windowControlsInsets: windowControls)
        XCTAssertEqual(leftToRight.controls.back.minX, 114)
        XCTAssertEqual(leftToRight.controls.back.minY, leftToRight.controls.skip.minY)
        XCTAssertEqual(bounds.maxX - leftToRight.controls.skip.maxX, 16)

        // In right-to-left, Skip takes the left corner and moves in instead, while Back keeps its margin.
        let rightToLeft = measure(bounds: bounds, safeAreaInsets: insets, compact: false, rightToLeft: true,
                                  windowControlsInsets: windowControls)
        XCTAssertEqual(rightToLeft.controls.skip.minX, 114)
        XCTAssertEqual(bounds.maxX - rightToLeft.controls.back.maxX, 16)

        // Without window controls, Back keeps its usual margin.
        let plain = measure(bounds: bounds, safeAreaInsets: insets, compact: false)
        XCTAssertEqual(plain.controls.back.minX, 16)
    }

    // MARK: - Fixtures

    private func measure(bounds: CGRect, safeAreaInsets: UIEdgeInsets, compact: Bool, sheet: Bool = false,
                         rightToLeft: Bool = false, strip: CGRect? = nil,
                         occlusions: [CGRect] = [], primaryWidth: CGFloat = 0,
                         windowControlsInsets: UIEdgeInsets? = nil) -> WelcomeControlsLayout.Result {
        let environment = WelcomeControlsLayout.Environment(
            bounds: bounds, safeAreaInsets: safeAreaInsets, isCompact: compact, isSheet: sheet,
            isRightToLeft: rightToLeft, verticalBarStrip: strip, occlusions: occlusions,
            windowControlsInsets: windowControlsInsets
        )
        let measurements = WelcomeControlsLayout.Measurements(
            back: CGSize(width: 44, height: 44),
            skip: (title: CGSize(width: 68, height: 44), icon: CGSize(width: 44, height: 44)),
            progressSize: { _ in CGSize(width: 96, height: 26) },
            primaryHeight: { _ in compact ? 44 : 56 }, progressDotInset: 16,
            primaryWidth: primaryWidth
        )
        return WelcomeControlsLayout(environment: environment, maximumContentWidth: 600,
                                     measurements: measurements).makeLayout()
    }

    private func controlFrames(_ layout: WelcomeControlsLayout.Result) -> [CGRect] {
        [layout.controls.back, layout.controls.skip, layout.controls.primary, layout.controls.progress]
    }

    private func rotated(_ frame: CGRect, in bounds: CGRect) -> CGRect {
        CGRect(x: bounds.maxX - frame.maxX, y: bounds.maxY - frame.maxY,
               width: frame.width, height: frame.height)
    }
}
