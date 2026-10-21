import UIKit
import XCTest
@testable import WelcomeKit

/// How the hosted controller measures its pages to size a floating sheet.
final class WelcomeSheetSizingTests: XCTestCase {

    @MainActor
    func testSmallPortraitSheetLeavesRoomAroundTallPagesAndTracksWindowResizing() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }

        // Present a page with very tall media as a sheet in a small, portrait, regular-width window.
        let media = LifecycleMediaView()
        media.height = { _ in 600 }
        let controller = WelcomeViewController(pages: [
            WelcomePage(id: "tall", title: "A taller page", media: WelcomeMedia { media },
                        options: [WelcomeOption(id: "last", title: "The final choice")])
        ], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        host.window.frame.size = CGSize(width: 669, height: 951)
        host.presenter.traitOverrides.horizontalSizeClass = .regular
        await host.present(controller, forcingFullScreen: false)
        let container = try XCTUnwrap(controller.presentationController?.containerView)

        // The presentation container inherits the simulator's real window traits independently
        // of the presenter override. Both must represent the mocked regular-width window.
        container.traitOverrides.horizontalSizeClass = .regular
        container.updateTraitsIfNeeded()
        container.setNeedsLayout()
        container.layoutIfNeeded()
        layout(controller)

        // The room a sheet may occupy, inset from the container's safe area.
        func availableBounds() -> CGRect {
            container.bounds.inset(by: container.safeAreaInsets).insetBy(dx: 16, dy: 16)
        }

        // The sheet takes the minimum width and 80% of that height, and the media fills the content width.
        XCTAssertEqual(controller.preferredContentSize.width, 540, accuracy: 0.5)
        XCTAssertEqual(controller.preferredContentSize.height, floor(availableBounds().height * 0.8), accuracy: 0.5)
        XCTAssertEqual(media.bounds.width, 476, accuracy: 0.5)
        XCTAssertEqual(try XCTUnwrap(media.measuredWidths.last), media.bounds.width, accuracy: 0.5)

        // A capped sheet scrolls its last choice fully above the footer instead of clipping it.
        let scroll: UIScrollView = try find("welcome.content.tall", in: controller.view)
        let option: UIControl = try find("welcome.option.tall.last", in: controller.view)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height
        XCTAssertLessThanOrEqual(option.convert(option.bounds, to: controller.view).maxY,
                                 primary.convert(primary.bounds, to: controller.view).minY)

        // A regular-width resize can cross the small-window threshold without changing traits.
        host.window.frame.size.width = 820
        host.window.layoutIfNeeded()
        container.setNeedsLayout()
        container.layoutIfNeeded()
        layout(controller)
        XCTAssertEqual(controller.preferredContentSize.width, WelcomeAppearance().maximumContentWidth + 64, accuracy: 0.5)
        XCTAssertGreaterThan(controller.preferredContentSize.height, availableBounds().height * 0.8)

        // Shrinking back to a small window returns the sheet to the minimum width and the 80% height cap.
        host.window.frame.size = CGSize(width: 669, height: 880)
        host.window.layoutIfNeeded()
        container.setNeedsLayout()
        container.layoutIfNeeded()
        layout(controller)
        XCTAssertEqual(controller.preferredContentSize.width, 540, accuracy: 0.5)
        XCTAssertEqual(controller.preferredContentSize.height, floor(availableBounds().height * 0.8), accuracy: 0.5)

        // Folding back to compact width restores the full-screen presentation.
        host.presenter.traitOverrides.horizontalSizeClass = .compact
        host.presenter.updateTraitsIfNeeded()
        container.traitOverrides.horizontalSizeClass = .compact
        container.updateTraitsIfNeeded()
        container.setNeedsLayout()
        container.layoutIfNeeded()
        layout(controller)
        XCTAssertEqual(controller.view.frame, container.bounds)
        XCTAssertEqual(controller.presentationBackgroundView.layer.cornerRadius, 0)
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
        await host.present(controller, forcingFullScreen: false)
        host.presenter.traitOverrides.horizontalSizeClass = .regular
        host.presenter.updateTraitsIfNeeded()

        // The sheet is as wide as the content and its margins, and exactly as tall as the tallest
        // page needs between the controls, so nothing scrolls where the screen allows that height.
        let size = controller.preferredContentSize
        XCTAssertEqual(size.width, WelcomeAppearance().maximumContentWidth + 64, accuracy: 0.5)
        controller.view.frame.size = size
        layout(controller)
        let scroll: UIScrollView = try find("welcome.content.tall", in: controller.view)
        XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height, accuracy: 1)

        // And no taller than needed: the content ends one padding plus the 4-point clearance
        // above the footer, rather than floating up into spare room.
        let page = try XCTUnwrap(scroll.superview as? WelcomePageContentView)
        XCTAssertEqual(page.contentDepthBeneathControls, -WelcomePageContentView.scrollingPadding - 4, accuracy: 1)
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

    @MainActor
    func testSheetGoesWideWithSideBySidePagesOnAShortScreen() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }

        // Present a page with media as a sheet in a tall, regular-width window.
        let media = WelcomeMedia {
            let view = LifecycleMediaView()
            view.height = { _ in 200 }
            return view
        }
        let controller = WelcomeViewController(pages: [
            WelcomePage(id: "first", title: "A page with media", body: "And a body beneath it.", media: media),
            informationPage("second")
        ], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        host.window.frame.size = CGSize(width: 820, height: 1180)
        let screenHeight = host.window.bounds.height
        await host.present(controller, forcingFullScreen: false)
        host.presenter.traitOverrides.horizontalSizeClass = .regular
        host.presenter.updateTraitsIfNeeded()
        layout(controller)

        // Find the page's media and title, measured in the controller's coordinate space.
        let scroll: UIScrollView = try find("welcome.content.first", in: controller.view)
        let mediaView = try XCTUnwrap(descendants(scroll).first { $0 is LifecycleMediaView })
        let title: UIView = try find("welcome.title.first", in: controller.view)
        func frame(_ view: UIView) -> CGRect { view.convert(view.bounds, to: controller.view) }

        // On a tall screen the sheet is as wide as the content, with the media above the text.
        let stackedWidth = controller.preferredContentSize.width
        XCTAssertLessThan(stackedWidth, 736)
        XCTAssertLessThanOrEqual(frame(mediaView).maxY, frame(title).minY)

        // A screen shorter than 800 points can't fit a tall sheet, so the sheet goes wide and the
        // media moves beside the text, while Back stays at the top and the primary button below.
        host.window.frame.size.height = 700
        host.window.layoutIfNeeded()
        try await Task.sleep(nanoseconds: 100_000_000)
        layout(controller)
        XCTAssertEqual(controller.preferredContentSize.width, 736)
        XCTAssertGreaterThanOrEqual(frame(mediaView).minX, frame(title).maxX)

        // The text and media sit one gap apart as a pair centered in the page.
        XCTAssertEqual(frame(title).minX, controller.view.bounds.width - frame(mediaView).maxX, accuracy: 1)

        // Back and Skip stay inside the sheet's top corners, with the primary button below the media.
        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        XCTAssertEqual(min(back.frame.minY, skip.frame.minY), controller.view.safeAreaInsets.top + 24, accuracy: 0.5)
        XCTAssertEqual(back.frame.minX, 24, accuracy: 0.5)
        XCTAssertGreaterThan(frame(primary).minY, frame(mediaView).maxY)

        // A tall screen again restores the stacked sheet.
        host.window.frame.size.height = screenHeight
        host.window.layoutIfNeeded()
        try await Task.sleep(nanoseconds: 100_000_000)
        layout(controller)
        XCTAssertEqual(controller.preferredContentSize.width, stackedWidth)
        XCTAssertLessThanOrEqual(frame(mediaView).maxY, frame(title).minY)
    }
}
