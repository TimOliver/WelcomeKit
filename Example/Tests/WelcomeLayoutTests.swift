import UIKit
import XCTest
@testable import WelcomeKit

/// The controller's frame layout in hosted views, independent of the simulator's screen.
final class WelcomeLayoutTests: XCTestCase {

    // MARK: - Controls Overlay

    @MainActor
    func testControlsShareAnOverlayAboveThePages() throws {
        let controller = WelcomeViewController(pages: [informationPage("first"), informationPage("second")],
                                               entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)

        // The overlay belongs to the same presentation content as the pager, so both take part
        // in the controller's zoom and fade while the shared background stays separate.
        let overlay: UIView = try find("welcome.controls", in: controller.view)
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)
        XCTAssertTrue(overlay.superview === controller.presentationContentView)
        XCTAssertTrue(pages.superview === controller.presentationContentView)
        XCTAssertEqual(overlay.frame, controller.presentationContentView.bounds)
        XCTAssertEqual(descendants(controller.view).filter {
            $0.accessibilityIdentifier == "welcome.controls"
        }.count, 1)
        let order = controller.presentationContentView.subviews
        XCTAssertGreaterThan(try XCTUnwrap(order.firstIndex(of: overlay)),
                             try XCTUnwrap(order.firstIndex(of: pages)))

        // All fixed controls and the decorative footer belong to that one overlay.
        for identifier in ["welcome.back", "welcome.skip", "welcome.primary", "welcome.progress",
                           "welcome.footer.background"] {
            let control: UIView = try find(identifier, in: controller.view)
            XCTAssertTrue(control.isDescendant(of: overlay), identifier)
        }

        // The overlay continues to cover the pager when its controls change to a landscape row.
        controller.view.frame.size = CGSize(width: 844, height: 390)
        setVerticalSizeClass(.compact, on: controller, in: host)
        XCTAssertEqual(overlay.frame, controller.presentationContentView.bounds)
        XCTAssertEqual(overlay.frame, pages.frame)
    }

    @MainActor
    func testOverlayReceivesButtonTouchesAndPassesOtherTouchesToThePages() throws {
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third")
        ], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)

        let overlay: UIView = try find("welcome.controls", in: controller.view)
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)
        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)

        func center(of view: UIView) -> CGPoint {
            view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: controller.view)
        }

        func assertButtonReceivesTouch(_ button: UIButton, file: StaticString = #filePath,
                                       line: UInt = #line) throws {
            let hit = try XCTUnwrap(controller.view.hitTest(center(of: button), with: nil),
                                   file: file, line: line)
            XCTAssertTrue(hit.isDescendant(of: button), file: file, line: line)
        }

        func assertTouchReachesPage(_ point: CGPoint, file: StaticString = #filePath,
                                    line: UInt = #line) throws {
            XCTAssertNil(overlay.hitTest(overlay.convert(point, from: controller.view), with: nil),
                         file: file, line: line)
            let hit = try XCTUnwrap(controller.view.hitTest(point, with: nil), file: file, line: line)
            // The pager remains an ancestor of the touched view, allowing its pan gesture to
            // begin anywhere outside an active button, including the noninteractive dots.
            XCTAssertTrue(hit.isDescendant(of: pages), file: file, line: line)
        }

        // Back is absent on the first page. Empty space and the indicator are also transparent
        // to touches, while Skip and Continue remain interactive.
        XCTAssertFalse(isShown(back))
        try assertTouchReachesPage(center(of: back))
        try assertTouchReachesPage(center(of: progress))
        try assertTouchReachesPage(CGPoint(x: controller.view.bounds.midX, y: controller.view.bounds.midY))
        try assertButtonReceivesTouch(skip)
        try assertButtonReceivesTouch(primary)

        // Moving through the flow changes which navigation button receives a touch without
        // changing the overlay's ability to pass touches through its other regions.
        try tap("welcome.primary", in: controller)
        try assertButtonReceivesTouch(back)
        try assertButtonReceivesTouch(skip)
        try tap("welcome.primary", in: controller)
        XCTAssertFalse(isShown(skip))
        try assertTouchReachesPage(center(of: skip))
        try assertButtonReceivesTouch(back)
        try assertButtonReceivesTouch(primary)
    }

    // MARK: - Rotation & Short Screens

    @MainActor
    func testRotationKeepsTheCurrentPageInPlaceInsteadOfScrollingPastOthers() throws {
        // Three pages in a portrait host attached to a window.
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third")
        ], entrance: nil)
        let host = ViewHost(controller, attachesToWindow: true)
        defer { host.close() }
        layout(controller)

        // Move to the last page before appearing, so the moves settle immediately.
        try tap("welcome.primary", in: controller)
        try tap("welcome.primary", in: controller)
        appear(controller)
        XCTAssertEqual(controller.currentPageID, "third")

        // Find the paging scroll view and the third page's container.
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)
        let page = try XCTUnwrap((try find("welcome.content.third", in: controller.view) as UIScrollView).superview)

        // Rotation lays out inside the system's animation. The scroll view's offset must animate
        // alongside the page's new position, rather than snapping while the pages slide past.
        UIView.animate(withDuration: 0.3) {
            controller.view.frame.size = CGSize(width: 844, height: 390)
            self.layout(controller)
        }
        let scrollMove = pages.layer.animation(forKey: "bounds.origin")
        let pageMove = page.layer.animation(forKey: "position")
        XCTAssertNotNil(scrollMove, "The scroll view's offset change was not animated")
        XCTAssertNotNil(pageMove)
        XCTAssertEqual(scrollMove?.duration ?? 0, pageMove?.duration ?? -1, accuracy: 0.001)

        // Both end with the same page filling the screen.
        XCTAssertEqual(controller.currentPageID, "third")
        XCTAssertEqual(pages.contentOffset.x, page.frame.minX, accuracy: 0.5)
        XCTAssertEqual(page.frame.width, 844, accuracy: 0.5)
    }

    @MainActor
    func testShortScreensPutControlsInOneBottomBarAndPagesSideBySide() throws {
        // Media that asks for a fixed 160-point height.
        let media = WelcomeMedia {
            let view = LifecycleMediaView()
            view.height = { _ in 160 }
            return view
        }

        // Three pages, the first two with media, in a landscape phone-sized host.
        let controller = WelcomeViewController(pages: [
            informationPage("first", media: media), informationPage("second", media: media),
            informationPage("third")
        ], entrance: nil)
        let host = ViewHost(controller, size: CGSize(width: 844, height: 390), attachesToWindow: true)
        defer { host.close() }

        // Compact height switches to the short-screen layout, then the flow moves to the second page.
        setVerticalSizeClass(.compact, on: controller, in: host)
        try tap("welcome.primary", in: controller)
        XCTAssertEqual(controller.currentPageID, "second")

        // Find each control and its frame in the controller's view.
        let bounds = controller.view.bounds
        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        let primaryFrame = primary.convert(primary.bounds, to: controller.view)
        let progressFrame = progress.convert(progress.bounds, to: controller.view)

        // Every control shares one row along the bottom: Back leading with the dots just after it,
        // and Skip beside a primary button taking up to a third of the bar, trailing.
        for frame in [back.frame, skip.frame, primaryFrame, progressFrame] {
            XCTAssertGreaterThan(frame.minY, bounds.midY)
            XCTAssertEqual(frame.midY, primaryFrame.midY, accuracy: 1)
        }
        XCTAssertLessThan(back.frame.maxX, progressFrame.midX)
        XCTAssertLessThan(progressFrame.midX, bounds.midX)
        XCTAssertLessThan(progressFrame.maxX, skip.frame.minX)
        XCTAssertLessThan(skip.frame.maxX, primaryFrame.minX)
        XCTAssertLessThanOrEqual(primaryFrame.width, bounds.width / 2)
        XCTAssertGreaterThan(primaryFrame.width, bounds.width / 4)
        XCTAssertTrue(isShown(back))

        // All controls sit above the bar's background, and Back stays tappable.
        let background: UIView = try find("welcome.footer.background", in: controller.view)
        let order = try XCTUnwrap(background.superview).subviews
        let backgroundIndex = try XCTUnwrap(order.firstIndex(of: background))
        for control in [back, skip, primary, progress] {
            XCTAssertGreaterThan(try XCTUnwrap(order.firstIndex(of: control)), backgroundIndex)
        }
        XCTAssertTrue(controller.view.hitTest(CGPoint(x: back.frame.midX, y: back.frame.midY), with: nil)?
            .isDescendant(of: back) == true)

        // The text leads and the media trails, with nothing above the text but the safe area.
        let title: UIView = try find("welcome.title.second", in: controller.view)
        let scroll: UIScrollView = try find("welcome.content.second", in: controller.view)
        let mediaView = try XCTUnwrap(descendants(scroll).first { $0 is LifecycleMediaView })
        let titleFrame = title.convert(title.bounds, to: controller.view)
        let mediaFrame = mediaView.convert(mediaView.bounds, to: controller.view)
        XCTAssertLessThanOrEqual(titleFrame.maxX, mediaFrame.minX)
        XCTAssertLessThan(titleFrame.maxY, back.frame.minY)
        XCTAssertLessThan(mediaFrame.maxY, back.frame.minY)

        // Scrolling toward the first page slides the dots into Back's place as it fades out.
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)
        let secondPageOffset = pages.contentOffset
        pages.contentOffset.x = secondPageOffset.x - pages.bounds.width / 2
        let halfwayFrame = progress.convert(progress.bounds, to: controller.view)
        pages.contentOffset.x = secondPageOffset.x - pages.bounds.width
        let firstPageFrame = progress.convert(progress.bounds, to: controller.view)
        XCTAssertLessThan(halfwayFrame.minX, progressFrame.minX)
        XCTAssertLessThan(firstPageFrame.minX, halfwayFrame.minX)

        // On the first page the first dot sits centered where Back was.
        let dotInset = (progress.size(forNumberOfPages: 1).width - 8) / 2
        XCTAssertEqual(firstPageFrame.minX + dotInset + 4, back.frame.midX, accuracy: 0.5)
        pages.contentOffset = secondPageOffset

        // A page without media stays in one column.
        try tap("welcome.primary", in: controller)
        let thirdTitle: UIView = try find("welcome.title.third", in: controller.view)
        let thirdFrame = thirdTitle.convert(thirdTitle.bounds, to: controller.view)
        XCTAssertEqual(thirdFrame.midX, bounds.midX, accuracy: 1)
    }

    @MainActor
    func testShortScreensAtAccessibilitySizesStackThePageButKeepTheBottomBar() throws {
        // Media that asks for a fixed 240-point height.
        let media = WelcomeMedia {
            let view = LifecycleMediaView()
            view.height = { _ in 240 }
            return view
        }

        // A compact-height landscape host at the largest accessibility text size.
        let controller = WelcomeViewController(pages: [
            informationPage("first", media: media), informationPage("second")
        ], entrance: nil)
        let host = ViewHost(controller, size: CGSize(width: 844, height: 390), attachesToWindow: true)
        defer { host.close() }
        setVerticalSizeClass(.compact, on: controller, in: host)
        setContentSizeCategory(.accessibilityExtraExtraExtraLarge, on: controller, in: host)
        layout(controller)

        // The text keeps the full width below the media, and the page scrolls.
        let title: UIView = try find("welcome.title.first", in: controller.view)
        let scroll: UIScrollView = try find("welcome.content.first", in: controller.view)
        let mediaView = try XCTUnwrap(descendants(scroll).first { $0 is LifecycleMediaView })
        XCTAssertGreaterThanOrEqual(title.convert(title.bounds, to: scroll).minY,
                                    mediaView.convert(mediaView.bounds, to: scroll).maxY)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)

        // The controls stay in the bottom bar.
        let skip = try navigationButton("welcome.skip", in: controller)
        XCTAssertGreaterThan(skip.frame.minY, controller.view.bounds.midY)
    }

    @MainActor
    func testMediaChoosesItsOwnSizeBesideTheText() throws {
        // A page with a tall 1:2 image in a compact-height landscape host.
        let image = UIGraphicsImageRenderer(size: CGSize(width: 100, height: 200)).image { _ in }
        let controller = WelcomeViewController(pages: [
            WelcomePage(id: "first", title: "First", media: .image(image))
        ], entrance: nil)
        let host = ViewHost(controller, size: CGSize(width: 844, height: 390), attachesToWindow: true)
        defer { host.close() }
        setVerticalSizeClass(.compact, on: controller, in: host)

        // A tall image scales down to fit the short screen beside the text instead of scrolling,
        // and sits centered in its column at its own width.
        let scroll: UIScrollView = try find("welcome.content.first", in: controller.view)
        let imageView = try XCTUnwrap(descendants(scroll).first { $0 is UIImageView && $0.superview !== scroll })
        XCTAssertEqual(imageView.bounds.width * 2, imageView.bounds.height, accuracy: 1)
        XCTAssertLessThanOrEqual(scroll.contentSize.height, scroll.bounds.height + 0.5)

        // The title ends before the image's column begins.
        let title: UIView = try find("welcome.title.first", in: controller.view)
        XCTAssertLessThanOrEqual(title.convert(title.bounds, to: controller.view).maxX,
                                 imageView.convert(imageView.bounds, to: controller.view).minX)
    }

    @MainActor
    func testButtonsShareTheStandardSizeInTheBottomBar() throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }

        // Two pages in a portrait phone-sized host.
        let controller = WelcomeViewController(pages: [informationPage("first"), informationPage("second")], entrance: nil)
        let host = ViewHost(controller, size: CGSize(width: 390, height: 844))
        defer { host.close() }
        layout(controller)

        // Find the navigation buttons and the primary button.
        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        let primary: UIButton = try find("welcome.primary", in: controller.view)

        // At the top, Back and Skip are the system's standard size, with a 44-point touch target,
        // and the primary button is large.
        XCTAssertEqual(back.configuration?.buttonSize, .medium)
        XCTAssertEqual(skip.frame.height, 44, accuracy: 0.5)
        XCTAssertEqual(back.frame.height, 44, accuracy: 0.5)
        XCTAssertEqual(primary.configuration?.buttonSize, .large)

        // Back's chevron is padded so its background fills the same 44 points as Skip's.
        let natural = back.sizeThatFits(CGSize(width: 1000, height: 1000))
        XCTAssertEqual(natural.height, 44, accuracy: 1)
        XCTAssertEqual(natural.width, 44, accuracy: 1)

        // In the bottom bar the primary button drops to the standard size and matches Skip's
        // height, so the row stays short.
        host.container.traitOverrides.verticalSizeClass = .compact
        host.container.updateTraitsIfNeeded()
        controller.view.frame.size = CGSize(width: 844, height: 390)
        layout(controller)
        XCTAssertEqual(primary.configuration?.buttonSize, .medium)
        let primaryFrame = primary.convert(primary.bounds, to: controller.view)
        XCTAssertEqual(primaryFrame.height, skip.frame.height, accuracy: 0.5)
        XCTAssertEqual(primaryFrame.midY, skip.frame.midY, accuracy: 0.5)
    }

    @MainActor
    func testPrimaryButtonTitleStaysCenteredAfterRotatingFromLandscape() throws {
        // A single page in a landscape host attached to a window.
        let controller = WelcomeViewController(pages: [informationPage("only")], entrance: nil)
        let host = ViewHost(controller, size: CGSize(width: 844, height: 390), attachesToWindow: true)
        defer { host.close() }

        // Starting in landscape lays the button out at the bottom bar's narrower width.
        setVerticalSizeClass(.compact, on: controller, in: host)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let title = try XCTUnwrap(primary.titleLabel)
        let landscapeWidth = primary.bounds.width
        XCTAssertEqual(title.frame.midX, primary.bounds.midX, accuracy: 1)

        // Rotation lays out inside its own animation. Widening the button there must still move
        // its title to the new center.
        UIView.animate(withDuration: 0.3) {
            controller.view.frame.size = CGSize(width: 390, height: 844)
            self.setVerticalSizeClass(.regular, on: controller, in: host)
        }
        XCTAssertGreaterThan(primary.bounds.width, landscapeWidth)
        XCTAssertEqual(title.frame.midX, primary.bounds.midX, accuracy: 1)
    }

    // MARK: - Safe Area, Text Size & Reading Direction

    @MainActor
    func testViewportResizeKeepsTheSelectedPageAndControlsInsideTheSafeArea() throws {
        // Three pages in a default host.
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third")
        ])
        let host = ViewHost(controller)
        defer { host.close() }

        // Advance to the second page before resizing.
        try tap("welcome.primary", in: controller)
        XCTAssertEqual(controller.currentPageID, "second")

        // Model a wide presentation with asymmetric cutouts and a bottom inset.
        controller.additionalSafeAreaInsets = UIEdgeInsets(top: 20, left: 30, bottom: 24, right: 12)
        controller.view.frame.size = CGSize(width: 900, height: 400)
        layout(controller)

        // The resize keeps the second page selected in both the flow and the page control.
        let collection: WelcomePagingView = try find("welcome.pages", in: controller.view)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        let safeBounds = controller.view.bounds.inset(by: controller.view.safeAreaInsets)
        XCTAssertEqual(controller.currentPageID, "second")
        XCTAssertEqual(progress.currentPage, 1)

        // Back leads and Skip trails at the top of the safe area, each a full touch target.
        let backFrame = try navigationButton("welcome.back", in: controller).frame
        let skipFrame = try navigationButton("welcome.skip", in: controller).frame
        for frame in [backFrame, skipFrame] {
            XCTAssertTrue(safeBounds.contains(frame))
            XCTAssertGreaterThanOrEqual(frame.width, 44)
            XCTAssertGreaterThanOrEqual(frame.height, 44)
        }
        XCTAssertLessThan(backFrame.maxX, skipFrame.minX)

        // The primary button stays inside the safe area, centered and no wider than the content.
        let primaryFrame = primary.convert(primary.bounds, to: controller.view)
        XCTAssertTrue(safeBounds.contains(primaryFrame))
        XCTAssertGreaterThanOrEqual(primaryFrame.width, 44)
        XCTAssertGreaterThanOrEqual(primaryFrame.height, 44)
        XCTAssertLessThanOrEqual(primaryFrame.width, WelcomeAppearance().maximumContentWidth)
        XCTAssertEqual(primaryFrame.midX, safeBounds.midX, accuracy: 0.5)

        // The pages stay scrolled to the second page, which fills the resized scroll view.
        XCTAssertEqual(collection.contentOffset.x, collection.bounds.width, accuracy: 0.5)
        let page = try XCTUnwrap((try find("welcome.content.second", in: controller.view) as UIScrollView).superview)
        XCTAssertEqual(page.bounds.size, collection.bounds.size)

        // Pages run edge to edge beneath the controls, with the visible content inset clear of them.
        try assertPageContentClearsControls("second", in: controller)
    }

    @MainActor
    func testLongNavigationTitlesRemainAccessibleAndPrimaryWrapsAtAccessibilitySizes() throws {
        // Long custom button titles on a small phone-sized host.
        let strings = WelcomeStrings(back: "Previous page", skip: "Maybe later",
                                     continue: "Continue to the next page", getStarted: "Start exploring the example")
        let controller = WelcomeViewController(
            pages: [informationPage("first"), informationPage("second"), informationPage("third")],
            strings: strings
        )
        let host = ViewHost(controller, size: CGSize(width: 320, height: 568))
        defer { host.close() }

        // Advance so Back is shown, then switch to a large accessibility text size.
        try tap("welcome.primary", in: controller)
        setContentSizeCategory(.accessibilityLarge, on: controller, in: host)
        layout(controller)

        // The primary button stays on screen and the page's content clears the controls.
        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let primaryFrame = primary.convert(primary.bounds, to: controller.view)
        XCTAssertLessThanOrEqual(primaryFrame.maxY, controller.view.bounds.height)
        try assertPageContentClearsControls("second", in: controller)

        // Like bar items, Back and Skip keep a fixed text size, and Back shows only its chevron.
        // The complete supplied titles remain available to VoiceOver and, enlarged, to the
        // Large Content Viewer.
        for (button, expectedTitle) in [(back, strings.back), (skip, strings.skip)] {
            let configuration = try XCTUnwrap(button.configuration)
            XCTAssertEqual(configuration.title, button === back ? nil : expectedTitle)
            XCTAssertEqual(button.accessibilityLabel, expectedTitle)
            XCTAssertTrue(button.showsLargeContentViewer)
            XCTAssertEqual(button.largeContentTitle, expectedTitle)
            XCTAssertTrue(button.interactions.contains { $0 is UILargeContentViewerInteraction })
            XCTAssertTrue(controller.view.bounds.contains(button.frame))
        }
        XCTAssertNotNil(back.configuration?.image)
        XCTAssertLessThan(back.frame.maxX, skip.frame.minX)

        // The primary button keeps its full title and wraps it rather than shrinking the text.
        let configuration = try XCTUnwrap(primary.configuration)
        let label = try XCTUnwrap(primary.titleLabel)
        XCTAssertEqual(configuration.title, strings.continue)
        XCTAssertEqual(configuration.titleLineBreakMode, .byWordWrapping)
        XCTAssertGreaterThanOrEqual(primary.bounds.width, 44)
        XCTAssertGreaterThanOrEqual(primary.bounds.height, 44)
        XCTAssertGreaterThan(label.bounds.width, 0)
        XCTAssertFalse(label.adjustsFontSizeToFitWidth)

        // The rendered title is the complete string, at a font enlarged past the default size.
        let renderedTitle = label.attributedText ?? NSAttributedString(string: label.text ?? "")
        XCTAssertEqual(renderedTitle.string, strings.continue)
        let attributedFont = renderedTitle.length > 0
            ? renderedTitle.attribute(.font, at: 0, effectiveRange: nil) as? UIFont : nil
        let renderedFont = try XCTUnwrap(attributedFont ?? label.font)
        XCTAssertGreaterThan(renderedFont.pointSize, 17)

        // Measure all of the primary title independently, so the button's
        // own line limit or truncation mode cannot hide clipped text.
        let measuredTitle = NSMutableAttributedString(attributedString: renderedTitle)
        renderedTitle.enumerateAttribute(.paragraphStyle, in: NSRange(location: 0, length: renderedTitle.length)) {
            value, range, _ in
            let paragraph = (value as? NSParagraphStyle)?.mutableCopy() as? NSMutableParagraphStyle
                ?? NSMutableParagraphStyle()
            paragraph.lineBreakMode = .byWordWrapping
            measuredTitle.addAttribute(.paragraphStyle, value: paragraph, range: range)
        }

        // The button's label is at least as tall as an unlimited wrapping label, and sits inside the button.
        let measurementLabel = UILabel()
        measurementLabel.font = label.font
        measurementLabel.numberOfLines = 0
        measurementLabel.lineBreakMode = .byWordWrapping
        measurementLabel.attributedText = measuredTitle
        let requiredHeight = measurementLabel.sizeThatFits(
            CGSize(width: label.bounds.width, height: .greatestFiniteMagnitude)).height
        XCTAssertGreaterThanOrEqual(label.bounds.height + 0.5, requiredHeight, "The primary button clips its title.")
        XCTAssertTrue(primary.bounds.contains(label.convert(label.bounds, to: primary)))
    }

    @MainActor
    func testRightToLeftLayoutMirrorsNavigationAndOptionRows() throws {
        // An options page between two information pages.
        let controller = WelcomeViewController(pages: [
            informationPage("first"),
            optionsPage("choices", choices: [WelcomeOption(id: "samples", title: "Sample content")]),
            informationPage("third")
        ], entrance: nil)

        // Every page stays in the hierarchy, so trait changes must reach later pages as well.
        let host = ViewHost(controller, attachesToWindow: true)
        defer { host.close() }

        // Model an RTL interface throughout the hierarchy. A semantic override
        // on the root view alone only describes that view's immediate content.
        if #available(iOS 17.0, *) {
            controller.traitOverrides.layoutDirection = .rightToLeft
            controller.updateTraitsIfNeeded()
            for view in descendants(controller.view) {
                view.updateTraitsIfNeeded()
            }
        } else {
            host.container.setOverrideTraitCollection(UITraitCollection(layoutDirection: .rightToLeft),
                                                      forChild: controller)
        }
        layout(controller)

        // Advance to the options page, where Back is shown.
        try tap("welcome.primary", in: controller)

        // The right-to-left direction reaches the buttons and the later page's option row.
        let back = try navigationButton("welcome.back", in: controller)
        let skip = try navigationButton("welcome.skip", in: controller)
        let option: UIControl = try find("welcome.option.choices.samples", in: controller.view)
        let title = try XCTUnwrap(descendants(option).compactMap { $0 as? UILabel }.first { $0.text == "Sample content" })
        let optionSwitch = try XCTUnwrap(descendants(option).compactMap { $0 as? UISwitch }.first)
        XCTAssertEqual(controller.view.effectiveUserInterfaceLayoutDirection, .rightToLeft)
        XCTAssertEqual(back.effectiveUserInterfaceLayoutDirection, .rightToLeft)
        XCTAssertEqual(option.effectiveUserInterfaceLayoutDirection, .rightToLeft)

        // Back leads on the right and Skip trails on the left, with the backward chevron mirrored.
        XCTAssertTrue(isShown(back))
        XCTAssertTrue(isShown(skip))
        XCTAssertGreaterThan(back.frame.minX, skip.frame.maxX)
        XCTAssertGreaterThan(back.frame.midX, controller.view.bounds.midX)

        // The switch trails the title, so it sits on the left in RTL without overlapping the text.
        XCTAssertLessThanOrEqual(optionSwitch.convert(optionSwitch.bounds, to: option).maxX,
                                 title.convert(title.bounds, to: option).minX)
        XCTAssertTrue(option.bounds.contains(title.convert(title.bounds, to: option)))
        XCTAssertEqual(controller.currentPageID, "choices")

        // Back still returns to the first page, where it hides again.
        try tap("welcome.back", in: controller)
        XCTAssertEqual(controller.currentPageID, "first")
        XCTAssertFalse(isShown(back))
    }

    @MainActor
    func testFooterBackgroundAppearsOnlyWhileContentFlowsBeneathIt() throws {
        // A tall options page and a short page in a landscape host at the largest text size.
        let tallPage = WelcomePage(id: "choices", title: "Choose how to personalize your experience",
                                   body: "These options can be changed later. Your preferences stay under your control.",
                                   options: [
                                       WelcomeOption(id: "sync", title: "Keep my preferences synchronized"),
                                       WelcomeOption(id: "analytics", title: "Share anonymous usage information")
                                   ])
        let controller = WelcomeViewController(pages: [tallPage, informationPage("short")], entrance: nil)
        let host = ViewHost(controller, size: CGSize(width: 844, height: 390))
        defer { host.close() }
        setContentSizeCategory(.accessibilityExtraExtraExtraLarge, on: controller, in: host)
        layout(controller)
        appear(controller)

        // Find the footer's background and confirm the tall page has to scroll.
        let background: UIVisualEffectView = try find("welcome.footer.background", in: controller.view)
        let scroll: UIScrollView = try find("welcome.content.choices", in: controller.view)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)

        // At the top, the tall page's content runs beneath the footer.
        XCTAssertNotNil(background.effect)
        XCTAssertNil(background.mask)
        XCTAssertFalse(background.isUserInteractionEnabled)

        // The blur may cover visible page content, but swiping its unoccupied margin must
        // still reach that page's vertical scroll view through the controls overlay.
        let overlay: UIView = try find("welcome.controls", in: controller.view)
        let backgroundFrame = background.convert(background.bounds, to: controller.view)
        let point = CGPoint(x: backgroundFrame.minX + 2, y: backgroundFrame.midY)
        XCTAssertNil(overlay.hitTest(overlay.convert(point, from: controller.view), with: nil))
        let hit = try XCTUnwrap(controller.view.hitTest(point, with: nil))
        XCTAssertTrue(hit.isDescendant(of: scroll))

        // Scrolled to the end, the content finishes above the footer.
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height
        XCTAssertNil(background.effect)

        // Swiping toward a page whose content fits, the background switches off past halfway.
        scroll.contentOffset.y = 0
        XCTAssertNotNil(background.effect)
        let collection: WelcomePagingView = try find("welcome.pages", in: controller.view)
        collection.scrollViewWillBeginDragging(collection)
        collection.contentOffset.x = collection.bounds.width * 0.4
        XCTAssertNotNil(background.effect)
        collection.contentOffset.x = collection.bounds.width * 0.6
        XCTAssertNil(background.effect)
    }

    @MainActor
    func testTallPageScrollsItsLastOptionClearOfTheFooter() throws {
        // A single options page whose choices each carry a detail line.
        let controller = WelcomeViewController(pages: [
            WelcomePage(id: "choices", title: "Choose how to personalize your experience",
                        body: "These options can be changed later. Your preferences stay under your control.",
                        options: [
                            WelcomeOption(id: "sync", title: "Keep my preferences synchronized",
                                          detail: "Make my preferences available on all of my devices."),
                            WelcomeOption(id: "analytics", title: "Share anonymous usage information",
                                          detail: "Help improve the app with optional reports.")
                        ])
        ], entrance: nil)

        // A landscape phone at an accessibility text size, where the page must scroll.
        let host = ViewHost(controller, size: CGSize(width: 844, height: 390))
        defer { host.close() }
        setContentSizeCategory(.accessibilityExtraExtraExtraLarge, on: controller, in: host)
        layout(controller)

        // Find the controls and the page's views, and confirm the page has to scroll.
        let skip = try navigationButton("welcome.skip", in: controller)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        let scroll: UIScrollView = try find("welcome.content.choices", in: controller.view)
        let heading: UIView = try find("welcome.title.choices", in: controller.view)
        let lastOption: UIControl = try find("welcome.option.choices.analytics", in: controller.view)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)

        // At the top, the heading keeps clear of Back and Skip. A page that must scroll may use
        // their row's height, but never sits under either button.
        let headingFrame = heading.convert(heading.bounds, to: controller.view)
        let back = try navigationButton("welcome.back", in: controller)
        XCTAssertFalse(headingFrame.intersects(back.frame))
        XCTAssertFalse(headingFrame.intersects(skip.frame))

        // At the bottom, the last option is fully visible above the footer.
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height
        let optionFrame = lastOption.convert(lastOption.bounds, to: controller.view)
        XCTAssertLessThanOrEqual(optionFrame.maxY, progress.convert(progress.bounds, to: controller.view).minY)

        // The wrapped title must not run underneath the switch.
        let title = try XCTUnwrap(descendants(lastOption).compactMap { $0 as? UILabel }.first {
            $0.text == "Share anonymous usage information"
        })
        let optionSwitch = try XCTUnwrap(descendants(lastOption).compactMap { $0 as? UISwitch }.first)
        XCTAssertLessThanOrEqual(title.convert(title.bounds, to: lastOption).maxX,
                                 optionSwitch.convert(optionSwitch.bounds, to: lastOption).minX)
    }

    // MARK: - Navigation Row Reclaim

    /// A sheet whose single page only fits if the page may use the navigation row's height.
    @available(iOS 17.0, *)
    @MainActor
    private func presentTightSheet(mediaWidth: CGFloat) async throws -> (ModalHost, WelcomeViewController) {
        // Media with a fixed height and a width capped at the requested value.
        let media = WelcomeMedia {
            let view = LifecycleMediaView()
            view.height = { _ in 300 }
            view.width = { min(mediaWidth, $0) }
            return view
        }

        // A media page followed by a second page, so Skip is shown on the first.
        let controller = WelcomeViewController(pages: [
            WelcomePage(id: "first", title: "A page with media", body: "And a body beneath it.", media: media),
            informationPage("second")
        ], entrance: nil)

        // Present as a sheet in an iPad-sized window with a regular width.
        let host = try ModalHost()
        host.window.frame.size = CGSize(width: 820, height: 1180)
        await host.present(controller)
        host.presenter.traitOverrides.horizontalSizeClass = .regular
        host.presenter.updateTraitsIfNeeded()
        layout(controller)

        // The row's reserve is everything above the content: the row and its gap, clear of the safe area.
        // The sheet is measured with the media at its roomiest gap, and with the roomy sheet's
        // taller padding, both of which the page gives up before needing the row, so take those away too.
        let back = try navigationButton("welcome.back", in: controller)
        let reserve = back.frame.maxY + 8 - controller.view.safeAreaInsets.top
        let gapRange = WelcomePageContentView.maximumMediaTextGap - WelcomePageContentView.minimumMediaTextGap
        let paddingRange = (WelcomePageContentView.Margins.roomySheet.vertical - WelcomePageContentView.Margins.standard.vertical) * 2
        var size = controller.preferredContentSize
        size.height -= reserve + gapRange + paddingRange
        controller.view.frame.size = size
        layout(controller)
        return (host, controller)
    }

    @MainActor
    func testPageKeepsTheNavigationRowWhenItsMediaWouldMeetBackOrSkip() async throws {
        guard #available(iOS 17.0, *) else { throw XCTSkip("Trait overrides need iOS 17.") }

        // A tight sheet whose media spans the page's full width.
        let (host, controller) = try await presentTightSheet(mediaWidth: .greatestFiniteMagnitude)
        defer { host.close() }

        // Find the page's media and Back.
        let scroll: UIScrollView = try find("welcome.content.first", in: controller.view)
        let media = try XCTUnwrap(descendants(scroll).first { $0 is LifecycleMediaView })
        let back = try navigationButton("welcome.back", in: controller)

        // Full-width media would run into the buttons, so the page stays below the row and scrolls.
        let mediaFrame = media.convert(media.bounds, to: controller.view)
        XCTAssertGreaterThanOrEqual(mediaFrame.minY, back.frame.maxY)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
    }
}
