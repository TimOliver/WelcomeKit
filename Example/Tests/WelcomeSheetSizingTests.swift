import UIKit
import XCTest
@testable import WelcomeKit

/// How the hosted controller measures its pages to size a floating sheet.
final class WelcomeSheetSizingTests: XCTestCase {

    @MainActor
    func testSheetFitsTheTallestPageIncludingItsOwnMargins() {
        func page(_ id: WelcomePage.ID, artwork: CGFloat, padding: CGFloat) -> WelcomePage {
            WelcomePage(id: id, title: "Hello", media: WelcomeMedia {
                let media = LifecycleMediaView()
                media.height = { _ in artwork }
                return media
            }, stackedLayout: .init(verticalMargin: padding))
        }
        // The taller artwork fits in the shorter page once both pages include their padding.
        let tall = WelcomeViewController(pages: [page("one", artwork: 600, padding: 8),
                                                page("two", artwork: 580, padding: 48)], entrance: nil)
        let short = WelcomeViewController(pages: [page("one", artwork: 600, padding: 8),
                                                 page("two", artwork: 580, padding: 8)], entrance: nil)
        let tallHost = ViewHost(tall)
        let shortHost = ViewHost(short)
        defer { tallHost.close(); shortHost.close() }
        layout(tall)
        layout(short)
        XCTAssertEqual(tall.preferredContentSize.height - short.preferredContentSize.height, 60, accuracy: 0.5)
    }

    @MainActor
    func testSheetSizeFitsTheTallestPageExactly() async throws {
        guard #available(iOS 17.0, *) else {
            throw XCTSkip("Overriding the presenting controller's size class needs iOS 17.")
        }

        // Present a short page and a tall one, with media, a body, and options, as a regular-width sheet.
        let media = WelcomeMedia {
            let view = LifecycleMediaView()
            view.height = { _ in 300 }
            return view
        }
        let controller = WelcomeViewController(pages: [
            informationPage("short"),
            WelcomePage(id: "tall", title: "A taller page", body: "With media, a body, and options.",
                        media: media, options: [
                            WelcomeOption(id: "one", title: "First option"),
                            WelcomeOption(id: "two", title: "Second option")
                        ])
        ], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        host.window.frame.size = CGSize(width: 820, height: 1180)
        host.window.traitOverrides.horizontalSizeClass = .regular
        await host.present(controller)

        // The sheet is as wide as the content and its roomy margins, and exactly as tall as the tallest
        // page needs between the controls, so nothing scrolls where the screen allows that height.
        let margins = WelcomePageContentView.Margins.roomySheet
        let size = controller.preferredContentSize
        XCTAssertEqual(size.width, WelcomeAppearance().maximumContentWidth + margins.horizontal * 2, accuracy: 0.5)
        controller.view.frame.size = size
        layout(controller)
        let scroll: UIScrollView = try find("welcome.content.tall", in: controller.view)
        XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height, accuracy: 1)

        // And no taller than needed: the content ends one padding plus the 4-point clearance
        // above the footer, rather than floating up into spare room.
        let page = try XCTUnwrap(scroll.superview as? WelcomePageContentView)
        XCTAssertEqual(page.contentDepthBeneathControls, -margins.vertical - 4, accuracy: 1)
        XCTAssertEqual(page.margins, margins)

        // Back sits further in from the roomy sheet's corner, which stays concentric with it.
        let back = try navigationButton("welcome.back", in: controller)
        let spacing = WelcomeControlsLayout.SheetSpacing.roomy
        let inset = spacing.cornerInset
        XCTAssertEqual(back.frame.minX, inset, accuracy: 0.5)
        XCTAssertEqual(back.frame.minY, inset, accuracy: 0.5)
        XCTAssertEqual(topLeftRadius(of: controller.presentationBackgroundView),
                       inset + back.frame.height / 2, accuracy: 0.5)

        // The primary button sits further above the roomy sheet's bottom edge too, with the page
        // indicator further above it.
        let primary = try primaryButton(in: controller)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        XCTAssertEqual(size.height - primary.frame.maxY, spacing.bottomInset, accuracy: 0.5)
        XCTAssertEqual(primary.frame.minY - progress.frame.maxY, spacing.indicatorGap, accuracy: 0.5)
    }

    @MainActor
    func testLayoutPassesReuseTheSheetMeasurementUntilSomethingChanges() {
        // Host a page whose media records every time it's measured.
        let media = LifecycleMediaView()
        let controller = WelcomeViewController(pages: [
            informationPage("first", media: WelcomeMedia { media }),
            informationPage("second")
        ], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)
        let measurements = media.measuredWidths.count
        XCTAssertGreaterThan(measurements, 0)

        // Layout runs often, such as as a swipe starts and lands. With nothing changed, neither the
        // sheet nor the page measures the media again.
        for _ in 0..<3 {
            controller.view.setNeedsLayout()
            layout(controller)
        }
        XCTAssertEqual(media.measuredWidths.count, measurements)
    }

    @MainActor
    func testSheetSizeNeverShrinksBelowTheSystemDefault() {
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        controller.loadViewIfNeeded()

        XCTAssertEqual(controller.preferredContentSize.height, 620)
        XCTAssertGreaterThanOrEqual(controller.preferredContentSize.width, 540)
    }

    @MainActor
    func testHostPreferredContentSizeTakesPrecedence() {
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        controller.preferredContentSize = CGSize(width: 700, height: 900)
        controller.loadViewIfNeeded()

        XCTAssertEqual(controller.preferredContentSize, CGSize(width: 700, height: 900))
    }

    /// Sheet fitting must use the requested bar padding even before layout has applied it.
    @MainActor
    func testPrimaryMeasurementMatchesLayoutAcrossSizeClasses() {
        let controls = WelcomeControlsView(numberOfPages: 2, appearance: WelcomeAppearance(),
                                           strings: WelcomeStrings(), animatesEntrance: false)
        controls.update(pagePosition: 0, displayedPage: 0, isAnimatingPageChange: false, isEnabled: true)
        for compact in [true, false] {
            let environment = WelcomeControlsLayout.Environment(
                bounds: CGRect(x: 0, y: 0, width: 736, height: 620),
                safeAreaInsets: .zero, isCompact: compact, isSheet: true, isRightToLeft: false
            )
            let measured = controls.measure(in: environment)
            let applied = controls.applyLayout(in: environment)
            XCTAssertEqual(measured.controls.primary, applied.controls.primary)
            XCTAssertEqual(measured.contentInsets, applied.contentInsets)
        }
    }

    @MainActor
    func testSheetMeasuresWithTheCompactBarOnShortScreens() throws {
        guard #available(iOS 17.0, *) else {
            throw XCTSkip("Trait overrides need iOS 17.")
        }

        // Host a text-only page tall enough that the sheet's height comes from measuring it.
        let controller = WelcomeViewController(pages: [
            WelcomePage(id: "wordy", title: "A title that wraps onto more lines as the text grows",
                        body: .plain(String(repeating: "Body text that wraps across the page. ", count: 40)))
        ], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }
        let rowsHeight = controller.preferredContentSize.height
        XCTAssertGreaterThan(rowsHeight, 620)

        // A short screen puts every control in one compact bar, so the measured sheet needs far less
        // height around the same text: more than the primary button's smaller size accounts for alone.
        setVerticalSizeClass(.compact, on: controller, in: host)
        XCTAssertGreaterThan(rowsHeight - controller.preferredContentSize.height, 50)
    }

    @MainActor
    func testSheetSizeGrowsWithTheTextSize() throws {
        guard #available(iOS 17.0, *) else {
            throw XCTSkip("Trait overrides need iOS 17.")
        }

        // Host a page of long, wrapping text at the standard text size.
        let controller = WelcomeViewController(pages: [
            WelcomePage(id: "wordy", title: "A title that wraps onto more lines as the text grows",
                        body: .plain(String(repeating: "Body text that wraps across the page. ", count: 40)),
                        options: [WelcomeOption(id: "one", title: "An option")])
        ], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }

        // Even at the standard size, the page needs more than the default sheet height.
        let standardHeight = controller.preferredContentSize.height
        XCTAssertGreaterThan(standardHeight, 620)

        // Switch to an accessibility text size.
        setContentSizeCategory(.accessibilityLarge, on: controller, in: host)
        layout(controller)

        // The sheet grows taller to fit the larger text.
        XCTAssertGreaterThan(controller.preferredContentSize.height, standardHeight)
    }
}
