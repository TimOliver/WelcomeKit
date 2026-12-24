import UIKit
import XCTest
@testable import WelcomeKit
@testable import WelcomeKitExample

/// A single page's media sizing, scrolling, and use of the navigation row, laid out without a controller.
final class WelcomePageContentTests: XCTestCase {

    // MARK: - Media Sizing & Dynamic Type

    @MainActor
    func testStackedPageOverridesMarginsAndAdaptsTheGapWithoutChangingColumns() throws {
        let media = LifecycleMediaView()
        let page = WelcomePage(id: "sample", title: "Sample", media: WelcomeMedia { media },
                               stackedLayout: .init(horizontalMargin: 16.25, verticalMargin: 12, mediaSpacing: 19...30))
        let content = WelcomePageContentView(page: page, appearance: WelcomeAppearance()) { _, _ in }
        content.margins = .roomySheet
        let composition = try XCTUnwrap(descendants(content).compactMap { $0 as? WelcomePageComposition }.first)
        let scroll: UIScrollView = try find("welcome.content.sample", in: content)
        content.frame = CGRect(x: 0, y: 0, width: 390, height: 120)
        content.layoutIfNeeded()
        let art = media.convert(media.bounds, to: content)
        XCTAssertEqual(art.minX, 16.25)
        XCTAssertEqual(art.width, 357.5, "Rounding must not take the media past its trailing margin")
        XCTAssertEqual(art.minY, 12)
        XCTAssertEqual(composition.titleView.frame.minY - media.bounds.height, 19)
        XCTAssertEqual(scroll.contentSize.height - composition.frame.maxY, 12)

        content.frame.size.height = 600
        content.layoutIfNeeded()
        XCTAssertEqual(composition.titleView.frame.minY - media.bounds.height, 30)
        content.arrangement = .sideBySide
        content.layoutIfNeeded()
        XCTAssertEqual(composition.frame.minX, page.columnLayout.leadingMargin)
        XCTAssertEqual(content.bounds.width - composition.frame.maxX, page.columnLayout.trailingMargin)
    }

    @MainActor
    func testZeroStackedPaddingCanFitExactlyAndNegativeSpacingDoesNotOverlap() throws {
        let media = LifecycleMediaView()
        let page = WelcomePage(id: "flush", title: "Flush", media: WelcomeMedia { media },
                               stackedLayout: .init(horizontalMargin: -1, verticalMargin: 0, mediaSpacing: -4...0))
        let content = WelcomePageContentView(page: page, appearance: WelcomeAppearance()) { _, _ in }
        let height = content.fittingHeight(forWidth: 320, arrangement: .stacked, margins: .standard)
        content.frame = CGRect(x: 0, y: 0, width: 320, height: height)
        content.layoutIfNeeded()
        let scroll: UIScrollView = try find("welcome.content.flush", in: content)
        let composition = try XCTUnwrap(descendants(content).compactMap { $0 as? WelcomePageComposition }.first)
        XCTAssertEqual(media.bounds.width, 320)
        XCTAssertEqual(composition.titleView.frame.minY, media.bounds.height)
        XCTAssertEqual(scroll.contentSize.height, height)
    }

    @MainActor
    func testWrappedTextAndListMoveInTogetherWithoutReflowing() throws {
        let page = WelcomePage(id: "import", title: "Add files",
                               body: "Applications, documents, photographs and music.",
                               media: .list([WelcomeMediaItem(title: "Files", subtitle: "Browse folders")]),
                               columnLayout: .init(spacing: 16))
        let composition = WelcomePageComposition(page: page, appearance: WelcomeAppearance()) { _, _ in }
        let list = try XCTUnwrap(composition.mediaView as? WelcomeListView)
        let body = try XCTUnwrap(composition.subviews.compactMap { $0 as? UILabel }.first { !$0.isHidden })
        let space = CGSize(width: 648, height: 500)
        // Keep the intended breaks independent of changes to the system font.
        body.font = .monospacedSystemFont(ofSize: 17, weight: .regular)
        let measured = composition.layout(in: space, sideBySide: true, applyingFor: nil)
        let paragraph = body.sizeThatFits(CGSize(width: 320, height: 500))
        for direction in [UIUserInterfaceLayoutDirection.leftToRight, .rightToLeft] {
            XCTAssertEqual(composition.layout(in: space, sideBySide: true, applyingFor: direction), measured)
            let cards = list.convert(list.bounds, to: composition)
            XCTAssertEqual(body.bounds.width, 320)
            XCTAssertEqual(body.bounds.height, ceil(paragraph.height))
            XCTAssertEqual(cards.width, 312)
            XCTAssertEqual(composition.titleView.frame.minX, body.frame.minX)
            XCTAssertEqual(direction == .leftToRight ? body.frame.minX : space.width - body.frame.maxX, 8)
            XCTAssertEqual(direction == .leftToRight ? space.width - cards.maxX : cards.minX, 8)
            XCTAssertFalse(body.frame.intersects(cards))
        }

        list.allowsColumnBalancing = false
        _ = composition.layout(in: space, sideBySide: true, applyingFor: .leftToRight)
        XCTAssertEqual(list.convert(list.bounds, to: composition).minX - body.frame.maxX, 16)
        list.allowsColumnBalancing = true

        // A full line takes precedence over white space left by the other lines.
        body.text = String(repeating: "W", count: 40)
        _ = composition.layout(in: space, sideBySide: true, applyingFor: .leftToRight)
        XCTAssertEqual(body.frame.minX, 0)
        XCTAssertEqual(list.convert(list.bounds, to: composition).maxX, space.width)

        body.text = "Short."
        _ = composition.layout(in: space, sideBySide: true, applyingFor: .leftToRight)
        XCTAssertEqual(body.frame.minX, 0)
    }

    @MainActor
    func testCustomMediaBalancesOnlyWrappedPlainTextWithoutOptions() {
        final class Illustration: UIView, WelcomeMediaView {
            var allowsColumnBalancing: Bool { true }
            func preferredSize(fitting size: CGSize, placement: WelcomeMediaPlacement) -> CGSize {
                CGSize(width: size.width, height: 120)
            }
        }

        func textInset(_ page: WelcomePage) -> CGFloat {
            let content = WelcomePageComposition(page: page, appearance: WelcomeAppearance()) { _, _ in }
            _ = content.layout(in: CGSize(width: 700, height: 500), sideBySide: true, applyingFor: .leftToRight)
            return content.titleView.frame.minX
        }
        var page = WelcomePage(id: "layout", title: "Title", body: "A paragraph that wraps across multiple lines.",
                               media: WelcomeMedia { LifecycleMediaView() }, maximumBodyWidth: 160)
        XCTAssertEqual(textInset(page), 0, "Custom media keeps the requested spacing by default")
        page.media = WelcomeMedia { Illustration() }
        XCTAssertEqual(textInset(page), 8)
        page.options = [WelcomeOption(id: "choice", title: "An option")]
        XCTAssertEqual(textInset(page), 0)
        page.options = []

        let line = NSMutableAttributedString(string: "One line")
        line.addAttribute(.font, value: UIFont.systemFont(ofSize: 40), range: NSRange(location: 4, length: 4))
        page.body = .attributed(line)
        XCTAssertEqual(textInset(page), 0, "A tall font on one line does not indicate wrapping")
    }

    @MainActor
    func testPageColumnSpacingReservesTheSameGapInBothReadingDirections() throws {
        let space = CGSize(width: 672, height: 400)
        let page = WelcomePage(id: "sample", title: "Sample", media: WelcomeMedia { LifecycleMediaView() })
        XCTAssertEqual(page.columnLayout.spacing, 40)
        for spacing in [page.columnLayout.spacing, 16, 0, -10] {
            var sample = page
            sample.columnLayout.spacing = spacing
            let composition = WelcomePageComposition(page: sample, appearance: WelcomeAppearance()) { _, _ in }
            let media = try XCTUnwrap(composition.mediaView)
            for direction in [UIUserInterfaceLayoutDirection.leftToRight, .rightToLeft] {
                let size = composition.layout(in: space, sideBySide: true, applyingFor: direction)
                let title = composition.titleView.frame
                let art = media.convert(media.bounds, to: composition)
                let gap = direction == .leftToRight ? art.minX - title.maxX : title.minX - art.maxX
                XCTAssertEqual(gap, max(0, spacing), accuracy: 0.5)
                XCTAssertEqual(title.width + gap + art.width, size.width, accuracy: 0.5)
            }
        }
    }

    @MainActor
    func testAsymmetricColumnMarginsMirrorAndLeaveStackedPagesUnchanged() throws {
        for rtl in [false, true] {
            let media = LifecycleMediaView()
            let page = WelcomePage(id: "sample", title: "Sample", media: WelcomeMedia { media },
                                   columnLayout: .init(leadingMargin: 48, spacing: 16, trailingMargin: 16))
            let content = WelcomePageContentView(page: page, appearance: WelcomeAppearance()) { _, _ in }
            content.semanticContentAttribute = rtl ? .forceRightToLeft : .forceLeftToRight
            content.frame = CGRect(x: 0, y: 0, width: 736, height: 500)
            content.arrangement = .sideBySide
            content.layoutIfNeeded()
            let composition = try XCTUnwrap(descendants(content).compactMap { $0 as? WelcomePageComposition }.first)
            let title = composition.titleView.convert(composition.titleView.bounds, to: content)
            let art = media.convert(media.bounds, to: content)
            XCTAssertEqual(rtl ? content.bounds.maxX - title.maxX : title.minX, 48, accuracy: 0.5)
            XCTAssertEqual(rtl ? art.minX : content.bounds.maxX - art.maxX, 16, accuracy: 0.5)

            content.arrangement = .stacked
            content.layoutIfNeeded()
            XCTAssertEqual(media.convert(media.bounds, to: content).midX, content.bounds.midX, accuracy: 0.5)
        }
    }

    /// Growing the gap above the title should reuse the media measurement from this pass.
    @MainActor
    func testOneMediaMeasurementPerPageLayout() {
        let media = LifecycleMediaView()
        let content = WelcomePageContentView(page: informationPage("media", media: WelcomeMedia { media }),
                                             appearance: WelcomeAppearance()) { _, _ in }
        content.frame = CGRect(x: 0, y: 0, width: 390, height: 800)
        content.layoutIfNeeded()
        XCTAssertEqual(media.measuredWidths.count, 1)

        // Changing columns requires a new measurement, even if the viewport is unchanged.
        content.arrangement = .sideBySide
        content.layoutIfNeeded()
        XCTAssertEqual(media.measuredWidths.count, 2)
        XCTAssertLessThan(media.measuredWidths.last ?? .infinity, media.measuredWidths.first ?? 0)
    }

    @MainActor
    func testMediaSizingUsesAvailableWidthAndUpdatesWhenTheViewportChanges() throws {
        // Media half as tall as it is wide, on a page hosted alone in a 320-point-wide view.
        let mediaView = LifecycleMediaView()
        mediaView.height = { $0 / 2 }
        let content = WelcomePageContentView(page: informationPage("media", media: WelcomeMedia { mediaView }),
                                             appearance: WelcomeAppearance()) { _, _ in }
        let contentController = UIViewController()
        contentController.view = content
        let host = ViewHost(contentController, size: CGSize(width: 320, height: 240))
        defer { host.close() }
        layout(contentController)

        // The media is measured at the width inside the page's margins, and its height follows.
        let firstWidth = try XCTUnwrap(mediaView.measuredWidths.last)
        XCTAssertEqual(firstWidth, 256, accuracy: 0.5)
        XCTAssertEqual(mediaView.bounds.height, firstWidth / 2, accuracy: 0.5)

        // Widening the view re-measures the media at the new width.
        content.frame.size.width = 500
        layout(contentController)
        let nextWidth = try XCTUnwrap(mediaView.measuredWidths.last)
        XCTAssertEqual(nextWidth, 436, accuracy: 0.5)
        XCTAssertEqual(mediaView.bounds.height, nextWidth / 2, accuracy: 0.5)

        // On a wide view, the media stops at the content's maximum width.
        content.frame.size.width = 1024
        layout(contentController)
        let maximumWidth = WelcomeAppearance().maximumContentWidth
        XCTAssertEqual(try XCTUnwrap(mediaView.measuredWidths.last), maximumWidth, accuracy: 0.5)
        XCTAssertEqual(mediaView.bounds.height, maximumWidth / 2, accuracy: 0.5)
    }

    @MainActor
    func testMediaWithoutAHeightOverrideIsMeasuredBySizeThatFits() throws {
        // The media's own fitting height at the page's content width is a sensible size.
        let mediaView = FittingMediaView()
        let expectedHeight = mediaView.sizeThatFits(CGSize(width: 272, height: CGFloat.greatestFiniteMagnitude)).height
        XCTAssertGreaterThan(expectedHeight, 32)
        XCTAssertLessThan(expectedHeight, 200)

        // Host the media alone on a page.
        let content = WelcomePageContentView(page: informationPage("fitting-media", media: WelcomeMedia { mediaView }),
                                             appearance: WelcomeAppearance()) { _, _ in }
        let contentController = UIViewController()
        contentController.view = content
        let host = ViewHost(contentController, size: CGSize(width: 320, height: 400))
        defer { host.close() }
        layout(contentController)

        // The page uses that fitting height, and the media's label fits inside it.
        XCTAssertEqual(mediaView.bounds.height, expectedHeight, accuracy: 0.5)
        XCTAssertTrue(mediaView.bounds.contains(mediaView.label.frame))
    }

    @MainActor
    func testImageMediaIsSizedToTheImageAspectRatio() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 200, height: 50)).image { _ in }
        let mediaView = WelcomeMedia.image(image, accessibilityLabel: "Banner").makeView()

        let size = mediaView.preferredSize(fitting: CGSize(width: 300, height: CGFloat.greatestFiniteMagnitude),
                                           placement: .aboveText)
        XCTAssertEqual(size.width, 300, accuracy: 0.5)
        XCTAssertEqual(size.height, 75, accuracy: 0.5)
        XCTAssertTrue(mediaView.isAccessibilityElement)
        XCTAssertEqual(mediaView.accessibilityLabel, "Banner")
    }

    @MainActor
    func testImageMediaWithoutADescriptionIsDecorative() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 10, height: 10)).image { _ in }
        let mediaView = WelcomeMedia.image(image).makeView()

        XCTAssertFalse(mediaView.isAccessibilityElement)
    }

    @MainActor
    func testLargeDynamicTypeContentScrollsInAShortViewportWithoutShrinkingText() throws {
        // A long options page in a short viewport at the largest accessibility text size.
        let page = WelcomePage(
            id: "large-text",
            title: "Choose how to personalize your experience",
            body: "These options can be changed later. Your preferences stay under your control.",
            options: [
                WelcomeOption(id: "sync", title: "Keep my preferences synchronized",
                              detail: "Make my preferences available on all of my devices."),
                WelcomeOption(id: "analytics", title: "Share anonymous usage information",
                              detail: "Help improve the app with optional reports.")
            ]
        )
        let content = WelcomePageContentView(page: page, appearance: WelcomeAppearance()) { _, _ in }
        let contentController = UIViewController()
        contentController.view = content
        let host = ViewHost(contentController, size: CGSize(width: 320, height: 240))
        defer { host.close() }
        setContentSizeCategory(.accessibilityExtraExtraExtraLarge, on: contentController, in: host)
        layout(contentController)

        // The page scrolls only vertically, and the heading wraps at full size rather than shrinking.
        let scroll: UIScrollView = try find("welcome.content.large-text", in: content)
        let heading: UILabel = try find("welcome.title.large-text.0", in: content)
        let lastOption: UIControl = try find("welcome.option.large-text.analytics", in: content)
        XCTAssertEqual(content.traitCollection.preferredContentSizeCategory, .accessibilityExtraExtraExtraLarge)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
        XCTAssertEqual(scroll.contentSize.width, scroll.bounds.width, accuracy: 0.5)
        XCTAssertGreaterThan(heading.font.pointSize, 34)
        XCTAssertFalse(heading.adjustsFontSizeToFitWidth)
        XCTAssertEqual(heading.numberOfLines, 0)

        // The last option grows with the text and ends within the scrollable content.
        XCTAssertGreaterThanOrEqual(lastOption.bounds.height, 64)
        let optionFrame = lastOption.convert(lastOption.bounds, to: scroll)
        XCTAssertLessThanOrEqual(optionFrame.maxY, scroll.contentSize.height + 0.5)
    }

    @MainActor
    func testMaximumBodyWidthNarrowsOnlyTheBodyAtTheLeadingEdge() throws {
        // A page whose body may grow only 300 points wide, in a view with room for the full column.
        let page = WelcomePage(id: "narrowBody", title: "A heading",
                               body: "A body long enough to wrap once it is held narrower than the column.",
                               caption: "A caption that keeps the column's full width.",
                               maximumBodyWidth: 300)
        let content = WelcomePageContentView(page: page, appearance: WelcomeAppearance()) { _, _ in }
        let controller = UIViewController()
        controller.view = content
        let host = ViewHost(controller, size: CGSize(width: 1024, height: 800))
        defer { host.close() }

        for direction in [UITraitEnvironmentLayoutDirection.leftToRight, .rightToLeft] {
            content.semanticContentAttribute = direction == .rightToLeft ? .forceRightToLeft : .forceLeftToRight
            layout(controller)

            // The body keeps to 300 points, while the heading and caption fill the column.
            let title: UIView = try find("welcome.title.narrowBody", in: content)
            let labels = descendants(content).compactMap { $0 as? UILabel }
            let body = try XCTUnwrap(labels.first { $0.attributedText?.string.hasPrefix("A body") == true })
            let caption = try XCTUnwrap(labels.first { $0.attributedText?.string.hasPrefix("A caption") == true })
            let titleFrame = title.convert(title.bounds, to: content)
            let bodyFrame = body.convert(body.bounds, to: content)
            XCTAssertEqual(bodyFrame.width, 300, accuracy: 0.5)
            XCTAssertEqual(caption.convert(caption.bounds, to: content).width, titleFrame.width, accuracy: 0.5)

            // The body stays against the heading's leading edge in either direction.
            if direction == .rightToLeft {
                XCTAssertEqual(bodyFrame.maxX, titleFrame.maxX, accuracy: 0.5)
            } else {
                XCTAssertEqual(bodyFrame.minX, titleFrame.minX, accuracy: 0.5)
            }
        }
    }

    @MainActor
    func testStackedMediaKeepsTheFullWidthUnlessItAsksForLess() throws {
        // One page with default-width media and one whose media asks for 200 points.
        let fullWidth = LifecycleMediaView()
        let narrow = LifecycleMediaView()
        narrow.width = { _ in 200 }
        let controller = WelcomeViewController(pages: [
            informationPage("full", media: WelcomeMedia { fullWidth }),
            informationPage("narrow", media: WelcomeMedia { narrow })
        ], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)

        // Media takes the page's width by default, so it can place its own content; media that
        // asks for less sits at the leading edge, aligned with the text.
        let fullScroll: UIScrollView = try find("welcome.content.full", in: controller.view)
        let fullTitle: UIView = try find("welcome.title.full", in: controller.view)
        let fullFrame = fullWidth.convert(fullWidth.bounds, to: fullScroll)
        let fullTitleFrame = fullTitle.convert(fullTitle.bounds, to: fullScroll)
        XCTAssertEqual(fullFrame.minX, fullTitleFrame.minX, accuracy: 0.5)
        XCTAssertEqual(fullFrame.width, fullTitleFrame.width, accuracy: 0.5)
        // The controller also measures pages for the sheet, so look for the on-screen width among the measurements.
        XCTAssertTrue(fullWidth.measuredWidths.contains { abs($0 - fullTitleFrame.width) < 0.5 })

        // The narrow media keeps its 200 points, aligned with the title's leading edge.
        let narrowScroll: UIScrollView = try find("welcome.content.narrow", in: controller.view)
        let narrowTitle: UIView = try find("welcome.title.narrow", in: controller.view)
        let narrowFrame = narrow.convert(narrow.bounds, to: narrowScroll)
        let narrowTitleFrame = narrowTitle.convert(narrowTitle.bounds, to: narrowScroll)
        XCTAssertEqual(narrowFrame.width, 200, accuracy: 0.5)
        XCTAssertEqual(narrowFrame.minX, narrowTitleFrame.minX, accuracy: 0.5)
        XCTAssertEqual(try XCTUnwrap(narrow.measuredWidths.last), 200, accuracy: 0.5)
    }

    // MARK: - Scrolling Beneath the Controls

    @MainActor
    func testTopBarOverlapTracksScrollingAndKeepsTheLastOptionReachable() throws {
        // A tall options page beneath an 80-point top bar, with no footer.
        let media = LifecycleMediaView()
        media.height = { _ in 600 }
        let page = WelcomePage(id: "topBar", title: "Choose how to begin", media: WelcomeMedia { media },
                               options: [WelcomeOption(id: "last", title: "Add starter projects")])
        let content = WelcomePageContentView(page: page, appearance: WelcomeAppearance()) { _, _ in }
        content.geometry.headerBottom = 80
        content.geometry.contentInsets = UIEdgeInsets(top: 84, left: 0, bottom: 34, right: 0)
        let controller = UIViewController()
        controller.view = content
        let host = ViewHost(controller, size: CGSize(width: 320, height: 400))
        defer { host.close() }
        layout(controller)

        // The page has to scroll, but starts below the top bar.
        let scroll: UIScrollView = try find("welcome.content.topBar", in: content)
        let option: UIControl = try find("welcome.option.topBar.last", in: content)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
        XCTAssertLessThan(content.contentDepthBeneathControls, 0,
                          "Content starts below the top bar, even when the page must scroll.")

        // Scrolling moves the beginning beneath the top controls. Returning to the start
        // clears them again, so the controller can remove the bar's background.
        scroll.contentOffset.y = 64
        XCTAssertGreaterThan(content.contentDepthBeneathControls, 16)
        scroll.contentOffset.y = 0
        XCTAssertLessThan(content.contentDepthBeneathControls, 0)

        // There is no bottom footer to reserve. The last choice remains fully reachable
        // between the top bar and the bottom safe area.
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height
        let visibleBounds = content.bounds.inset(by: content.geometry.contentInsets)
        let optionFrame = option.convert(option.bounds, to: content)
        XCTAssertTrue(visibleBounds.contains(optionFrame))
        XCTAssertEqual(visibleBounds.maxY - optionFrame.maxY,
                       WelcomePageContentView.scrollingPadding, accuracy: 0.5)
    }

    // MARK: - Components

    @MainActor
    func testRepeatedActivationAndDeactivationReachTheMediaOnlyOnce() {
        // A page whose media counts its lifecycle calls.
        let media = LifecycleMediaView()
        var activations = 0
        var deactivations = 0
        media.onActive = { activations += 1 }
        media.onInactive = { deactivations += 1 }
        let content = WelcomePageContentView(page: informationPage("media", media: WelcomeMedia { media }),
                                             appearance: WelcomeAppearance()) { _, _ in }

        // Activating an active page, or deactivating an inactive one, changes nothing.
        content.deactivate()
        XCTAssertEqual(deactivations, 0)
        content.activate()
        XCTAssertEqual(content.activate(), 0)
        XCTAssertEqual(activations, 1)
        content.deactivate()
        content.deactivate()
        XCTAssertEqual(deactivations, 1)
        XCTAssertFalse(content.isActive)
    }

    @MainActor
    func testDraggingFromAnOptionRowScrollsThePageInsteadOfToggling() {
        // Large text can fill the page with option rows, so a drag starting on one must still scroll.
        let scrollView = WelcomePageScrollView()
        XCTAssertTrue(scrollView.touchesShouldCancel(in: UIControl()))
        XCTAssertTrue(scrollView.touchesShouldCancel(in: UILabel()))
    }

    @MainActor
    func testCompactBarKeepsAWrappedOptionOnScreenWithoutShrinkingIt() throws {
        // Fixed line breaks give the same tall option on both switch styles.
        let option = WelcomeOption(id: "sync", title: "Enable\nsync", detail: "Across all\nyour devices")
        let page = WelcomePage(id: "setup", title: "Finish\nsetup",
                               body: "Choose\nwhich items\nto keep\nin sync.",
                               caption: "You can change this\nany time.",
                               media: WelcomeMedia { LifecycleMediaView() }, options: [option])
        let content = WelcomePageContentView(page: page, appearance: WelcomeAppearance()) { _, _ in }
        content.arrangement = .sideBySide
        content.frame = CGRect(x: 0, y: 0, width: 678, height: 466)
        content.geometry = .init(contentInsets: .init(top: 86, left: 0, bottom: 42, right: 0), headerBottom: 82)
        content.layoutIfNeeded()

        let scroll: UIScrollView = try find("welcome.content.setup", in: content)
        let row: WelcomeOptionRow = try find("welcome.option.setup.sync", in: content)
        let title: WelcomeTitleView = try find("welcome.title.setup", in: content)
        let visible = content.bounds.inset(by: content.geometry.contentInsets)
        XCTAssertTrue(visible.contains(title.convert(title.bounds, to: content)))
        XCTAssertTrue(visible.contains(row.convert(row.bounds, to: content)))
        XCTAssertEqual(row.bounds.height, row.sizeThatFits(row.bounds.size).height)
        XCTAssertEqual(row.layer.cornerRadius, 16)
        XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height)

        // When even the tighter spacing cannot fit, the whole row remains reachable.
        content.frame.size.height -= 80
        content.layoutIfNeeded()
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height
        let shorter = content.bounds.inset(by: content.geometry.contentInsets)
        XCTAssertTrue(shorter.contains(row.convert(row.bounds, to: content)))

        // Rotating back should restore the fit and clear the old scroll offset.
        content.frame.size.height += 80
        content.layoutIfNeeded()
        XCTAssertEqual(scroll.contentOffset, .zero)
        XCTAssertTrue(visible.contains(row.convert(row.bounds, to: content)))
    }

    @MainActor
    func testOptionRowKeepsItsTouchTargetBeforeItHasAWidth() {
        // Measured before layout gives it any width, a row still reserves its minimum height.
        let row = WelcomeOptionRow(option: WelcomeOption(id: "sync", title: "Sync", detail: "Across devices"),
                                   appearance: WelcomeAppearance()) { _ in }
        XCTAssertEqual(row.sizeThatFits(.zero), CGSize(width: 0, height: 64))
    }

    @MainActor
    func testRetitledHeadingRemovesTheLinesItNoLongerNeeds() {
        // A three-line heading replaced with one line keeps only one label.
        let title = WelcomeTitleView()
        let font = UIFont.systemFont(ofSize: 34)
        title.setText(NSAttributedString(string: "One\nTwo\nThree"), font: font, color: .label)
        XCTAssertEqual(title.lineLabels.count, 3)
        title.setText(NSAttributedString(string: "One"), font: font, color: .label)
        XCTAssertEqual(title.lineLabels.map(\.text), ["One"])
        XCTAssertEqual(title.subviews.count, 1)
        XCTAssertEqual(title.accessibilityLabel, "One")
    }

    // MARK: - Navigation Row Reclaim

    @MainActor
    func testMediaIntersectionDefaultsToItsWholeBounds() {
        // Media without an override occupies its entire bounds.
        let fullContent: any WelcomeMediaView = LifecycleMediaView(frame: CGRect(x: 0, y: 0, width: 200, height: 120))
        XCTAssertTrue(fullContent.contentIntersects(CGRect(x: 0, y: 0, width: 16, height: 16)))
        XCTAssertFalse(fullContent.contentIntersects(CGRect(x: 210, y: 0, width: 16, height: 16)))
    }

    @MainActor
    func testMediaShapeReceivesLocalButtonBoundsAtItsRestingPosition() throws {
        // The media's empty leading corner can share Back's row. Its remaining content is
        // solid, so moving Back across into that content must restore regular scrolling.
        let media = ShapeMediaView()
        let page = WelcomePage(id: "shape", title: "Shape", media: WelcomeMedia { media },
                               options: [WelcomeOption(id: "last", title: "Add starter projects")])
        let content = WelcomePageContentView(page: page, appearance: WelcomeAppearance()) { _, _ in }
        content.geometry.contentInsets = UIEdgeInsets(top: 80, left: 0, bottom: 100, right: 0)
        content.geometry.footerTop = 300
        let back = CGRect(x: 16, y: 20, width: 44, height: 44)
        content.geometry.navigationRow = .init(top: back.minY, obstacles: [back])
        let controller = UIViewController()
        controller.view = content
        let host = ViewHost(controller, size: CGSize(width: 320, height: 400))
        defer { host.close() }
        layout(controller)

        let scroll: UIScrollView = try find("welcome.content.shape", in: content)
        let option: UIControl = try find("welcome.option.shape.last", in: content)
        let localBack = media.convert(back, from: content)
        XCTAssertTrue(media.bounds.intersects(localBack))
        XCTAssertFalse(media.occupiedBounds.intersects(localBack))
        XCTAssertEqual(try XCTUnwrap(media.intersectionQueries.last), localBack)
        XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height, accuracy: 0.5)
        XCTAssertEqual(option.convert(option.bounds, to: content).maxY, 300, accuracy: 0.5)

        // An entrance moves the rendered view, but overlap checks must still use where it
        // will settle. Otherwise the same page can start scrolling halfway through its entrance.
        let container = try XCTUnwrap(media.superview)
        container.transform = CGAffineTransform(translationX: 60, y: 128)
        layout(controller)
        XCTAssertEqual(try XCTUnwrap(media.intersectionQueries.last), localBack)
        XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height, accuracy: 0.5)
        container.transform = .identity

        // Put the button over the occupied portion of the media at the fitting position.
        let blockedBack = back.offsetBy(dx: 120, dy: 0)
        XCTAssertTrue(media.occupiedBounds.intersects(media.convert(blockedBack, from: content)))
        content.geometry.navigationRow = .init(top: blockedBack.minY, obstacles: [blockedBack])
        layout(controller)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
        XCTAssertGreaterThanOrEqual(media.convert(media.bounds, to: content).minY, blockedBack.maxY)
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height
        XCTAssertLessThan(option.convert(option.bounds, to: content).maxY, 300)
    }

    /// All four example pages should fit the Duo's split-screen pane at the default text size.
    @MainActor
    func testExamplePagesFitInSplitScreenWithoutScrolling() throws {
        let pages = ExampleWelcome.pages()
        let controller = WelcomeViewController(pages: pages, appearance: ExampleWelcome.appearance(), entrance: nil)
        let host = ViewHost(controller, size: CGSize(width: 469, height: 669))
        defer { host.close() }
        setContentSizeCategory(.large, on: controller, in: host)

        // The test host has no system insets. Supply the pane's home indicator and
        // let the real controls and pager calculate each page's available space.
        let controls = try XCTUnwrap(descendants(controller.view).compactMap { $0 as? WelcomeControlsView }.first)
        let pager: WelcomePagingView = try find("welcome.pages", in: controller.view)
        let insets = UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 0)
        let environment = WelcomeControlsLayout.Environment(bounds: controller.view.bounds, safeAreaInsets: insets,
                                                             isCompact: false, isSheet: false, isRightToLeft: false)
        let result = controls.applyLayout(in: environment)
        pager.layoutPages(in: controller.view.bounds, sheet: WelcomeSheetLayout(space: nil), controls: result)
        for (page, content) in zip(pages, pager.pages) {
            content.layoutIfNeeded()
            let scroll: UIScrollView = try find("welcome.content.\(page.id.rawValue)", in: content)
            XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height, accuracy: 0.5, page.id.rawValue)
            XCTAssertEqual(scroll.contentOffset, .zero)
        }

        // The fan can share the top row with Back, leaving the switch clear of the dots.
        let last = try XCTUnwrap(pager.pages.last)
        let fan = try XCTUnwrap(descendants(last).compactMap { $0 as? SampleCardsView }.first)
        let back = result.controls.back
        XCTAssertLessThan(fan.convert(fan.bounds, to: last).minY, back.maxY)
        XCTAssertFalse(fan.contentIntersects(fan.convert(back, from: last)))
        let option: UIControl = try find("welcome.option.samples.addSamples", in: last)
        XCTAssertLessThanOrEqual(option.convert(option.bounds, to: last).maxY, result.controls.progress.minY)
    }

    @MainActor
    func testExampleFinalPageUsesTheCardFanShapeToFitBesideBackOnASmallPhone() throws {
        // Match an SE's portrait viewport and status bar, measuring the real example and the
        // native controls. The cards' enclosing rectangle overlaps Back, but their edges don't.
        let appearance = ExampleWelcome.appearance()
        let page = try XCTUnwrap(ExampleWelcome.pages().last)
        let content = WelcomePageContentView(page: page, appearance: appearance) { _, _ in }
        let controls = WelcomeControlsView(numberOfPages: 4, appearance: appearance,
                                           strings: WelcomeStrings(), animatesEntrance: false)
        let controller = UIViewController()
        controller.view = content
        let host = ViewHost(controller, size: CGSize(width: 375, height: 667))
        defer { host.close() }
        content.addSubview(controls)
        controls.update(pagePosition: 3, displayedPage: 3, isAnimatingPageChange: false, isEnabled: true)

        func applyControls() -> WelcomeControlsLayout.Result {
            controls.frame = content.bounds
            let environment = WelcomeControlsLayout.Environment(
                bounds: content.bounds,
                safeAreaInsets: UIEdgeInsets(top: 20, left: 0, bottom: 0, right: 0),
                isCompact: false, isSheet: false, isRightToLeft: false,
                verticalBarStrip: nil, occlusions: []
            )
            let result = controls.applyLayout(in: environment)
            content.geometry = result.pageGeometry(navigationObstacles: [result.controls.back])
            layout(controller)
            return result
        }

        let result = applyControls()
        let media = try XCTUnwrap(descendants(content).compactMap { $0 as? SampleCardsView }.first)
        let scroll: UIScrollView = try find("welcome.content.samples", in: content)
        let option: UIControl = try find("welcome.option.samples.addSamples", in: content)
        let mediaFrame = media.convert(media.bounds, to: content)
        let optionFrame = option.convert(option.bounds, to: content)
        let geometry = "media=\(mediaFrame), option=\(optionFrame), back=\(result.controls.back), "
            + "progress=\(result.controls.progress), scroll=\(scroll.contentSize)"

        XCTAssertTrue(media.convert(media.contentBounds, to: content).intersects(result.controls.back), geometry)
        XCTAssertFalse(media.contentIntersects(media.convert(result.controls.back, from: content)), geometry)
        XCTAssertGreaterThanOrEqual(mediaFrame.minY, result.controls.back.minY, geometry)
        XCTAssertLessThanOrEqual(optionFrame.maxY, result.controls.progress.minY, geometry)
        XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height, accuracy: 0.5, geometry)
        XCTAssertEqual(scroll.contentOffset, .zero)

        // Shape-aware fitting must not clip taller content just to eliminate its scroll range.
        content.frame.size.height -= 80
        let shorter = applyControls()
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
        XCTAssertGreaterThanOrEqual(media.convert(media.bounds, to: content).minY, shorter.controls.back.maxY)
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height
        XCTAssertLessThan(option.convert(option.bounds, to: content).maxY, shorter.controls.progress.minY)
    }

    @MainActor
    func testExampleFinalPageDoesNotScrollWhenItClearsThePortraitGutterControls() throws {
        // Measure the real example and live controls in a portrait screen with a system bar
        // down its right edge. Synthetic button sizes miss small differences at this tight fit.
        let appearance = ExampleWelcome.appearance()
        let page = try XCTUnwrap(ExampleWelcome.pages().last)
        let content = WelcomePageContentView(page: page, appearance: appearance) { _, _ in }
        let controls = WelcomeControlsView(numberOfPages: 4, appearance: appearance,
                                           strings: WelcomeStrings(), animatesEntrance: false)
        let controller = UIViewController()
        controller.view = content
        let host = ViewHost(controller, size: CGSize(width: 466, height: 678))
        defer { host.close() }
        content.addSubview(controls)
        controls.update(pagePosition: 3, displayedPage: 3, isAnimatingPageChange: false, isEnabled: true)

        func applyControls() -> WelcomeControlsLayout.Result {
            controls.frame = content.bounds
            let environment = WelcomeControlsLayout.Environment(
                bounds: content.bounds,
                safeAreaInsets: UIEdgeInsets(top: 0, left: 0, bottom: 34, right: 84),
                isCompact: false, isSheet: false, isRightToLeft: false,
                verticalBarStrip: CGRect(x: 382, y: 0, width: 84, height: content.bounds.height - 34),
                occlusions: [CGRect(x: 400, y: 28, width: 38, height: 38),
                             CGRect(x: 382, y: 100, width: 84, height: 100)]
            )
            let result = controls.applyLayout(in: environment)
            content.geometry = result.pageGeometry(navigationObstacles: [result.controls.back])
            layout(controller)
            return result
        }

        let result = applyControls()
        let media = try XCTUnwrap(descendants(content).compactMap { $0 as? SampleCardsView }.first)
        let scroll: UIScrollView = try find("welcome.content.samples", in: content)
        let option: UIControl = try find("welcome.option.samples.addSamples", in: content)
        let mediaFrame = media.convert(media.bounds, to: content)
        let optionFrame = option.convert(option.bounds, to: content)
        let geometry = "media=\(mediaFrame), option=\(optionFrame), footer=\(result.background), "
            + "primary=\(result.controls.primary), progress=\(result.controls.progress), "
            + "insets=\(result.contentInsets), scroll=\(scroll.contentSize), viewport=\(scroll.bounds.size)"

        // When the last choice is already clear of the controls, trailing scroll padding must
        // not create an otherwise unnecessary scroll range that can cut off the card fan.
        XCTAssertGreaterThanOrEqual(mediaFrame.minY, 20, geometry)
        XCTAssertLessThanOrEqual(optionFrame.maxY, result.controls.progress.minY, geometry)
        XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height, accuracy: 0.5, geometry)
        XCTAssertEqual(scroll.contentOffset, .zero)

        // Shrink just past the measured fit so this still checks scrolling if the artwork changes.
        let originalHeight = content.bounds.height
        let spaceBelow = result.controls.progress.minY - optionFrame.maxY
        let spaceAbove = mediaFrame.minY - 20
        content.frame.size.height -= spaceBelow + spaceAbove + 1
        let shorter = applyControls()
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height
        XCTAssertLessThan(option.convert(option.bounds, to: content).maxY, shorter.controls.progress.minY)

        // Returning to a fitting viewport removes the old scroll range and resets its offset,
        // so rotating or unfolding cannot leave the card fan scrolled off the top.
        content.frame.size.height = originalHeight
        _ = applyControls()
        XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height, accuracy: 0.5)
        XCTAssertEqual(scroll.contentOffset, .zero)
        XCTAssertGreaterThanOrEqual(media.convert(media.bounds, to: content).minY, 20)
    }

    @MainActor
    func testExampleFinalPageUsesEmptyMediaMarginsToKeepItsOptionAboveTheFooter() throws {
        // The example's final page between a top inset and a footer, with Back in the leading corner.
        let page = try XCTUnwrap(ExampleWelcome.pages().last)
        let content = WelcomePageContentView(page: page, appearance: ExampleWelcome.appearance()) { _, _ in }
        content.geometry.contentInsets = UIEdgeInsets(top: 76, left: 0, bottom: 112, right: 0)
        content.geometry.footerTop = 536
        let back = CGRect(x: 24, y: 24, width: 44, height: 44)
        content.geometry.navigationRow = .init(top: back.minY, obstacles: [back])
        let controller = UIViewController()
        controller.view = content
        let host = ViewHost(controller, size: CGSize(width: 540, height: 644))
        defer { host.close() }
        layout(controller)

        // Find the card fan, the page's scroll view, and its option.
        let media = try XCTUnwrap(descendants(content).compactMap { $0 as? SampleCardsView }.first)
        let scroll: UIScrollView = try find("welcome.content.samples", in: content)
        let option: UIControl = try find("welcome.option.samples.addSamples", in: content)

        // The fan occupies only the center of its full-width view. Back may overlap an empty
        // margin, but must remain clear of the cards themselves at the initial scroll position.
        XCTAssertTrue(media.convert(media.bounds, to: content).intersects(back))
        XCTAssertGreaterThan(media.convert(media.bounds, to: content).minY, 24,
                             "The final page derives its top gap from the content ending at the footer.")
        XCTAssertFalse(media.contentBounds.isEmpty)
        XCTAssertFalse(media.convert(media.contentBounds, to: content).intersects(back))
        XCTAssertEqual(scroll.contentOffset, .zero)
        XCTAssertLessThanOrEqual(scroll.contentSize.height, scroll.bounds.height + 0.5)
        XCTAssertEqual(content.contentDepthBeneathControls, 0, accuracy: 0.5)

        // The option is on screen and ends exactly at the footer's top.
        let optionFrame = option.convert(option.bounds, to: content)
        XCTAssertGreaterThanOrEqual(optionFrame.minY, 0)
        XCTAssertEqual(optionFrame.maxY, 536, accuracy: 0.5)

        // The composition may start level with Back, but must not rise above its row even
        // when the cards themselves would still fit beside the button.
        let contentHeight = optionFrame.maxY - media.convert(media.bounds, to: content).minY
        let alignedFooterTop = contentHeight + back.minY
        content.geometry.footerTop = alignedFooterTop
        content.geometry.contentInsets.bottom = content.bounds.maxY - alignedFooterTop + 4
        layout(controller)
        XCTAssertEqual(media.convert(media.bounds, to: content).minY, back.minY, accuracy: 0.5)
        XCTAssertEqual(option.convert(option.bounds, to: content).maxY, alignedFooterTop, accuracy: 0.5)
        XCTAssertEqual(content.contentDepthBeneathControls, 0, accuracy: 0.5)
        XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height, accuracy: 0.5)
        let occupiedBounds = media.convert(media.contentBounds, to: content)
        XCTAssertFalse(occupiedBounds.offsetBy(dx: 0, dy: -1).intersects(back))

        // With one point less room, the media drops below Back's row and the page scrolls instead.
        content.geometry.footerTop = alignedFooterTop - 1
        content.geometry.contentInsets.bottom += 1
        layout(controller)
        XCTAssertGreaterThanOrEqual(media.convert(media.bounds, to: content).minY, back.maxY)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
        XCTAssertEqual(scroll.contentOffset, .zero)
    }

    @MainActor
    func testOverflowingPageKeepsRegularScrollingWhenContentWouldStartAboveSafeTop() throws {
        // A tall options page with a small top inset and a footer-sized bottom inset.
        let media = LifecycleMediaView()
        media.height = { _ in 600 }
        let page = WelcomePage(id: "tall", title: "Choose how to begin", media: WelcomeMedia { media },
                               options: [WelcomeOption(id: "last", title: "Add starter projects")])
        let content = WelcomePageContentView(page: page, appearance: WelcomeAppearance()) { _, _ in }
        content.geometry.contentInsets = UIEdgeInsets(top: 8, left: 0, bottom: 100, right: 0)
        let controller = UIViewController()
        controller.view = content
        let host = ViewHost(controller, size: CGSize(width: 320, height: 400))
        defer { host.close() }
        layout(controller)

        // Without a navigation row, the media starts 32 points down and the page scrolls.
        let scroll: UIScrollView = try find("welcome.content.tall", in: content)
        let originalHeight = scroll.contentSize.height
        XCTAssertEqual(media.convert(media.bounds, to: content).minY, 32, accuracy: 0.5)

        // Even with a clear top, aligning this tall page to the footer would put it above
        // the safe edge, so it scrolls with the smaller clearance used without navigation buttons.
        content.geometry.navigationRow = .init(top: 24, obstacles: [])
        layout(controller)
        XCTAssertEqual(media.convert(media.bounds, to: content).minY, 24, accuracy: 0.5)
        XCTAssertEqual(scroll.contentSize.height, originalHeight - 8, accuracy: 0.5)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)

        // The bottom padding still lets the final choice scroll fully clear of the footer.
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height
        let option: UIControl = try find("welcome.option.tall.last", in: content)
        let optionFrame = option.convert(option.bounds, to: content)
        let visibleBounds = content.bounds.inset(by: content.geometry.contentInsets)
        XCTAssertTrue(visibleBounds.contains(optionFrame))
        XCTAssertEqual(visibleBounds.maxY - optionFrame.maxY, WelcomePageContentView.scrollingPadding, accuracy: 0.5)
    }

    @MainActor
    func testPageWithSideNavigationKeepsTwentyPointsAboveItsContent() throws {
        // A short options page in a tall host, with a small top inset and a footer-sized bottom inset.
        let media = LifecycleMediaView()
        media.height = { _ in 100 }
        let page = WelcomePage(id: "gutter", title: "Choose how to begin", media: WelcomeMedia { media },
                               options: [WelcomeOption(id: "last", title: "Add starter projects")])
        let content = WelcomePageContentView(page: page, appearance: WelcomeAppearance()) { _, _ in }
        content.geometry.contentInsets = UIEdgeInsets(top: 8, left: 0, bottom: 100, right: 0)
        let controller = UIViewController()
        controller.view = content
        let host = ViewHost(controller, size: CGSize(width: 320, height: 1000))
        defer { host.close() }
        layout(controller)

        // Measure the content from the top of the media to the bottom of the option. The tall host
        // spaces the media at its roomiest gap, which narrows to its snuggest once space is tight.
        let scroll: UIScrollView = try find("welcome.content.gutter", in: content)
        let option: UIControl = try find("welcome.option.gutter.last", in: content)
        let gap = page.stackedLayout.mediaSpacing
        let contentHeight = option.convert(option.bounds, to: content).maxY
            - media.convert(media.bounds, to: content).minY
            - (gap.upperBound - gap.lowerBound)

        // Regular scrolling padding leaves too little room. With navigation beside it, the
        // content keeps 20 points above it and can still end exactly at the footer's edge.
        controller.view.frame.size.height = ceil(contentHeight) + content.geometry.contentInsets.bottom + 20
        layout(controller)
        XCTAssertEqual(media.convert(media.bounds, to: content).minY, 32, accuracy: 0.5)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
        content.geometry.navigationRow = .init(top: 20, obstacles: [])
        layout(controller)
        XCTAssertEqual(media.convert(media.bounds, to: content).minY, 20, accuracy: 0.5)
        XCTAssertEqual(content.contentDepthBeneathControls, 0, accuracy: 0.5)
        XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height, accuracy: 0.5)
        XCTAssertEqual(scroll.contentOffset, .zero)

        // One point less would bring footer-aligned content too close to the top. Keep the
        // top clearance and scroll instead, with the last option still fully reachable.
        controller.view.frame.size.height -= 1
        layout(controller)
        XCTAssertEqual(media.convert(media.bounds, to: content).minY, 20, accuracy: 0.5)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
        scroll.contentOffset.y = scroll.contentSize.height - scroll.bounds.height
        let visibleBounds = content.bounds.inset(by: content.geometry.contentInsets)
        let optionFrame = option.convert(option.bounds, to: content)
        XCTAssertTrue(visibleBounds.contains(optionFrame))
        XCTAssertGreaterThan(visibleBounds.maxY - optionFrame.maxY, 0)
    }

    @MainActor
    func testFittingPageKeepsItsBalancedPositionWhenSafeTopIsClear() throws {
        // A short page with small media and generous top and bottom insets.
        let media = LifecycleMediaView()
        media.width = { _ in 100 }
        media.height = { _ in 100 }
        let content = WelcomePageContentView(page: informationPage("short", media: WelcomeMedia { media }),
                                             appearance: WelcomeAppearance()) { _, _ in }
        content.geometry.contentInsets = UIEdgeInsets(top: 100, left: 0, bottom: 100, right: 0)
        let controller = UIViewController()
        controller.view = content
        let host = ViewHost(controller, size: CGSize(width: 320, height: 500))
        defer { host.close() }
        layout(controller)

        // The page fits without scrolling; record where its media starts.
        let scroll: UIScrollView = try find("welcome.content.short", in: content)
        let reservedTop = media.convert(media.bounds, to: content).minY
        XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height, accuracy: 0.5)

        // A page that already fits keeps its balanced position, even with clear space above it.
        content.geometry.navigationRow = .init(top: 44, obstacles: [])
        layout(controller)
        XCTAssertEqual(media.convert(media.bounds, to: content).minY, reservedTop, accuracy: 0.5)
        XCTAssertEqual(scroll.contentSize.height, scroll.bounds.height, accuracy: 0.5)
        XCTAssertEqual(scroll.contentOffset, .zero)
    }
}
