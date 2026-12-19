import UIKit
import XCTest
@testable import WelcomeKit
@testable import WelcomeKitExample

/// The one-time media entrances, and the built-in grid and list media that play them.
final class WelcomeMediaEntranceTests: XCTestCase {

    // MARK: - Page Lifecycle

    @MainActor
    func testMediaPreparesOnCreationAndPlaysOnceTheFirstTimeItsPageSettles() throws {
        guard !UIAccessibility.isVoiceOverRunning else {
            throw XCTSkip("Media entrances are skipped while VoiceOver is running.")
        }

        // A page whose media records its entrance calls.
        let media = EntranceMediaView()
        let content = WelcomePageContentView(page: informationPage("media", media: WelcomeMedia { media }),
                                             appearance: WelcomeAppearance()) { _, _ in }

        // The media hides its content as soon as it's created, before the page settles.
        XCTAssertEqual(media.events, ["prepare"])

        // Settling plays the entrance once, after the media's start.
        content.activate()
        XCTAssertEqual(media.events, ["prepare", "active", "play"])
        XCTAssertEqual(media.reducingMotion, UIAccessibility.isReduceMotionEnabled)

        // Returning to the page later doesn't replay it.
        content.deactivate()
        content.activate()
        XCTAssertEqual(media.events, ["prepare", "active", "play", "inactive", "active"])
    }

    @MainActor
    func testMediaWithoutAnEntranceIsLeftAlone() {
        // Media that implements neither requirement uses the protocol's empty defaults.
        let media = LifecycleMediaView()
        let content = WelcomePageContentView(page: informationPage("media", media: WelcomeMedia { media }),
                                             appearance: WelcomeAppearance()) { _, _ in }
        content.activate()
        XCTAssertTrue(media.isActive)
        XCTAssertEqual(media.alpha, 1)
    }

    // MARK: - App Icon

    @MainActor
    func testAppIconSizesAndClipsOnlyItsArtwork() throws {
        let image = try XCTUnwrap(UIImage(named: "AppIconArtwork"))
        let media = WelcomeMedia.appIcon(image, accessibilityLabel: "App icon")
        let icon = media.makeView()
        let space = CGSize(width: 320, height: 480)
        let size = icon.preferredSize(fitting: space, placement: .aboveText)
        XCTAssertEqual(size, CGSize(width: 148, height: 148))
        XCTAssertEqual(icon.preferredSize(fitting: space, placement: .besideText), CGSize(width: 200, height: 200))
        icon.frame = CGRect(origin: .zero, size: size)
        icon.layoutIfNeeded()
        let artwork = try XCTUnwrap(icon.subviews.first as? UIImageView)
        XCTAssertTrue(artwork.clipsToBounds)
        XCTAssertEqual(artwork.layer.cornerCurve, .continuous)
        XCTAssertGreaterThan(artwork.layer.cornerRadius, 0)
        XCTAssertFalse(icon.clipsToBounds)
        XCTAssertEqual(icon.layer.shadowPath?.boundingBox, icon.bounds)
        XCTAssertTrue(icon.isAccessibilityElement)
        XCTAssertEqual(icon.accessibilityLabel, "App icon")
        XCTAssertTrue(icon.accessibilityTraits.contains(.image))

        let custom = WelcomeMedia.appIcon(image, maximumSide: 90, maximumSideBesideText: 130).makeView()
        XCTAssertFalse(custom.isAccessibilityElement)
        XCTAssertEqual(custom.preferredSize(fitting: space, placement: .aboveText).width, 90)
        XCTAssertEqual(custom.preferredSize(fitting: space, placement: .besideText).width, 130)
        XCTAssertEqual(custom.preferredSize(fitting: CGSize(width: 100, height: 70), placement: .besideText),
                       CGSize(width: 70, height: 70))
    }

    @MainActor
    func testAppIconFollowsAppearanceAndInheritedTint() throws {
        let image = try XCTUnwrap(UIImage(named: "AppIconArtwork"))
        let controller = UIViewController()
        let host = ViewHost(controller, tintColor: .red)
        defer { host.close() }
        let icon = WelcomeMedia.appIcon(image).makeView()
        controller.view.addSubview(icon)
        controller.overrideUserInterfaceStyle = .light
        layout(controller)
        XCTAssertEqual(icon.layer.shadowColor, UIColor.black.cgColor)
        XCTAssertGreaterThan(icon.layer.shadowOffset.height, 0)
        let shadowRadius = icon.layer.shadowRadius

        controller.overrideUserInterfaceStyle = .dark
        layout(controller)
        XCTAssertEqual(icon.layer.shadowColor, UIColor.red.cgColor)
        XCTAssertEqual(icon.layer.shadowOffset, .zero)
        XCTAssertGreaterThan(icon.layer.shadowRadius, shadowRadius)
        host.window.tintColor = .blue
        XCTAssertEqual(icon.layer.shadowColor, UIColor.blue.cgColor)

        var appearance = WelcomeAppearance()
        appearance.tintColor = .green
        let themed = WelcomeMedia.appIcon(image).makeView(appearance: appearance)
        let custom = WelcomeMedia.appIcon(image, glowColor: .purple).makeView(appearance: appearance)
        controller.view.addSubview(themed)
        controller.view.addSubview(custom)
        XCTAssertEqual(themed.layer.shadowColor, UIColor.green.cgColor)
        XCTAssertEqual(custom.layer.shadowColor, UIColor.purple.cgColor)
        controller.overrideUserInterfaceStyle = .light
        layout(controller)
        XCTAssertEqual(custom.layer.shadowColor, UIColor.black.cgColor)
    }

    // MARK: - Arrival Timing

    /// The delay counts from the start of presentation. Playback still waits for UIKit.
    @MainActor
    func testEntranceDelayRunsDuringAnimatedPresentation() async throws {
        guard !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isReduceMotionEnabled else {
            throw XCTSkip("This test needs the presentation spring and the first page's entrance.")
        }
        let media = EntranceMediaView()
        let delay = 0.3
        let controller = WelcomeViewController(pages: [informationPage("first", media: WelcomeMedia { media })],
                                               entrance: WelcomeEntrance(delay: delay))
        let host = try ModalHost()
        defer { host.close() }

        await host.present(controller, animated: true)
        let overlap = CACurrentMediaTime() - (try XCTUnwrap(media.revealTime))
        let duration = WelcomeSheetAnimator.Timing.standard.duration
        XCTAssertEqual(overlap, duration - delay, accuracy: 0.1)
        XCTAssertEqual(media.events, ["prepare", "play", "active"])

        // Settling must leave the entrance running instead of resetting the artwork to full opacity.
        let opacity = try XCTUnwrap(media.superview?.layer.presentation()?.opacity)
        XCTAssertGreaterThan(opacity, 0)
        XCTAssertLessThan(opacity, 1)
    }

    /// A delay longer than the zoom keeps counting down without restarting at viewDidAppear.
    @MainActor
    func testEntranceDelayCanOutlastAnimatedPresentation() async throws {
        guard !UIAccessibility.isVoiceOverRunning else { throw XCTSkip("VoiceOver skips entrance delays.") }
        let media = EntranceMediaView()
        let duration = WelcomeSheetAnimator(isPresenting: true).transitionDuration(using: nil)
        let controller = WelcomeViewController(pages: [informationPage("first", media: WelcomeMedia { media })],
                                               entrance: WelcomeEntrance(delay: duration + 0.2))
        let host = try ModalHost()
        defer { host.close() }

        await host.present(controller, animated: true)
        let settled = CACurrentMediaTime()
        XCTAssertEqual(media.events, ["prepare"])
        for _ in 0..<60 where media.revealTime == nil {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertEqual(try XCTUnwrap(media.revealTime) - settled, 0.2, accuracy: 0.1)
        XCTAssertEqual(media.events, ["prepare", "active", "play"])
    }

    /// A zero delay reveals the artwork as the presentation begins.
    @MainActor
    func testDefaultEntranceStartsWithAnimatedPresentation() async throws {
        guard !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isReduceMotionEnabled else {
            throw XCTSkip("This test needs the presentation spring and the first page's entrance.")
        }
        let media = EntranceMediaView()
        let controller = WelcomeViewController(pages: [informationPage("first", media: WelcomeMedia { media })])
        let host = try ModalHost()
        defer { host.close() }

        await host.present(controller, animated: true)
        let overlap = CACurrentMediaTime() - (try XCTUnwrap(media.revealTime))
        XCTAssertEqual(overlap, WelcomeSheetAnimator.Timing.standard.duration, accuracy: 0.1)
        XCTAssertEqual(media.events, ["prepare", "play", "active"])
    }

    @MainActor
    func testDraggingStartsTheEntranceOnceSixtyPercentOfThePageIsOnScreen() throws {
        guard !UIAccessibility.isVoiceOverRunning else {
            throw XCTSkip("Media entrances are skipped while VoiceOver is running.")
        }

        // A second page whose media records its entrance, in a flow that has appeared and settled.
        let media = EntranceMediaView()
        let (controller, host, pages) = try settledFlow(secondMedia: media)
        defer { host.close() }
        let width = pages.bounds.width

        // Dragging half of the second page into view leaves its media hidden.
        pages.scrollViewWillBeginDragging(pages)
        pages.setContentOffset(CGPoint(x: width * 0.5, y: 0), animated: false)
        XCTAssertEqual(media.events, ["prepare"])

        // Three fifths of the page starts the entrance, before the page settles or activates.
        pages.setContentOffset(CGPoint(x: width * 0.6, y: 0), animated: false)
        XCTAssertEqual(media.events, ["prepare", "play"])
        XCTAssertEqual(controller.currentPageID, "first")

        // Letting the page slide back and dragging it in again doesn't replay it.
        pages.setContentOffset(.zero, animated: false)
        pages.scrollViewDidEndDecelerating(pages)
        pages.scrollViewWillBeginDragging(pages)
        pages.setContentOffset(CGPoint(x: width * 0.7, y: 0), animated: false)
        XCTAssertEqual(media.events, ["prepare", "play"])
    }

    @MainActor
    func testReleasedSwipeStartsTheEntranceEightyPercentOfTheWayIn() throws {
        guard !UIAccessibility.isVoiceOverRunning else {
            throw XCTSkip("Media entrances are skipped while VoiceOver is running.")
        }

        let media = EntranceMediaView()
        let (controller, host, pages) = try settledFlow(secondMedia: media)
        defer { host.close() }
        let width = pages.bounds.width

        // A short drag released toward the second page.
        pages.scrollViewWillBeginDragging(pages)
        pages.setContentOffset(CGPoint(x: width * 0.2, y: 0), animated: false)
        var target = CGPoint(x: width, y: 0)
        pages.scrollViewWillEndDragging(pages, withVelocity: CGPoint(x: 1, y: 0), targetContentOffset: &target)

        // Decelerating past the drag threshold doesn't start it; nearing the end of its travel does.
        pages.setContentOffset(CGPoint(x: width * 0.7, y: 0), animated: false)
        XCTAssertEqual(media.events, ["prepare"])
        pages.setContentOffset(CGPoint(x: width * 0.8, y: 0), animated: false)
        XCTAssertEqual(media.events, ["prepare", "play"])
        XCTAssertEqual(controller.currentPageID, "first")

        // Settling activates the media without replaying its entrance.
        pages.setContentOffset(CGPoint(x: width, y: 0), animated: false)
        pages.scrollViewDidEndDecelerating(pages)
        XCTAssertEqual(media.events, ["prepare", "play", "active"])
    }

    @MainActor
    func testContinueStartsTheEntranceNearTheEndOfThePageChange() async throws {
        guard !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isReduceMotionEnabled else {
            throw XCTSkip("Continue jumps between pages with Reduce Motion, and VoiceOver skips the entrance.")
        }

        // Present a two-page flow modally so Continue animates.
        let media = EntranceMediaView()
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second", media: WelcomeMedia { media })
        ], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller)
        layout(controller)
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)
        let width = pages.bounds.width

        // Continue doesn't start the entrance straight away.
        try tap("welcome.primary", in: controller)
        XCTAssertEqual(media.events, ["prepare"])

        // Sample the page change until the entrance starts, noting how far the pages had moved.
        var progressAtReveal: CGFloat?
        for _ in 0..<60 where progressAtReveal == nil {
            try await Task.sleep(nanoseconds: 8_000_000)
            if media.events.contains("play") {
                progressAtReveal = (pages.layer.presentation()?.bounds.origin.x ?? pages.contentOffset.x) / width
            }
        }

        // It starts close to 80% of the way, still ahead of the page settling and activating.
        let progress = try XCTUnwrap(progressAtReveal, "The entrance should start during the page change")
        XCTAssertGreaterThan(progress, 0.7)
        XCTAssertLessThan(progress, 0.97)
        XCTAssertEqual(media.events, ["prepare", "play"])
    }

    /// A second trip to the same page must get its own media delay.
    @MainActor
    func testRedirectedContinueCancelsItsPendingMediaReveal() async throws {
        guard !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isReduceMotionEnabled else {
            throw XCTSkip("This test requires animated paging and media entrances.")
        }

        let media = EntranceMediaView()
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second", media: WelcomeMedia { media })
        ], entrance: nil)
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller)
        layout(controller)

        // Leave the second page before its reveal, then head back to it. Checking the
        // destination alone would let the first spring's timer reveal it too early.
        try tap("welcome.primary", in: controller)
        try await Task.sleep(nanoseconds: 80_000_000)
        try tap("welcome.back", in: controller)
        let restart = CACurrentMediaTime()
        try tap("welcome.primary", in: controller)
        for _ in 0..<60 where media.revealTime == nil {
            try await Task.sleep(nanoseconds: 10_000_000)
        }
        XCTAssertGreaterThan(try XCTUnwrap(media.revealTime) - restart, 0.13)
    }

    // MARK: - Grid

    /// A short first row can never require a second one, even at the largest column count.
    @MainActor
    func testGridHandlesAnOversizedColumnCount() {
        let grid = WelcomeMedia.grid(items(1), columns: .max).makeView()
        let size = grid.sizeThatFits(CGSize(width: 320, height: 800))
        XCTAssertEqual(size.width, 320)
        XCTAssertTrue(size.height.isFinite)
        XCTAssertGreaterThan(size.height, 0)
    }

    /// Sharing wrapping rules must preserve the different typography of the two media styles.
    @MainActor
    func testGridAndListKeepTheirOwnSubtitleStylesAndOmitMissingDetail() {
        let appearance = WelcomeAppearance()
        let item = WelcomeMediaItem(title: "Files", subtitle: "Browse your documents")
        let titleOnly = WelcomeMediaItem(title: item.title)
        let size = CGSize(width: 240, height: 800)

        let card = WelcomeGridItemView(item: item, appearance: appearance)
        let row = WelcomeListItemView(item: item, appearance: appearance)
        XCTAssertGreaterThan(card.sizeThatFits(size).height,
                             WelcomeGridItemView(item: titleOnly, appearance: appearance).sizeThatFits(size).height)
        XCTAssertGreaterThan(row.sizeThatFits(size).height,
                             WelcomeListItemView(item: titleOnly, appearance: appearance).sizeThatFits(size).height)

        for (view, style) in [(card as UIView, UIFont.TextStyle.caption1), (row as UIView, .subheadline)] {
            view.frame.size = view.sizeThatFits(size)
            view.layoutIfNeeded()
            let labels = view.subviews.compactMap { $0 as? UILabel }
            XCTAssertEqual(labels.count, 2)
            XCTAssertEqual(labels.last?.font, UIFont.preferredFont(forTextStyle: style))
            XCTAssertEqual(labels.last?.frame.minY ?? 0, (labels.first?.frame.maxY ?? 0) + 3, accuracy: 0.01)
        }
    }

    @MainActor
    func testGridFillsRowsInReadingOrderAndMirrorsForRightToLeft() throws {
        // Five cards in three columns leave a short last row.
        let grid = WelcomeMedia.grid(items(5), columns: 3).makeView()
        grid.frame = CGRect(x: 0, y: 0, width: 360, height: grid.sizeThatFits(CGSize(width: 360, height: 1000)).height)
        grid.layoutIfNeeded()
        let cards = grid.subviews

        // The first row spans the width, and the last row's cards sit at the leading edge.
        XCTAssertEqual(cards.count, 5)
        XCTAssertEqual(cards[0].frame.minX, 0, accuracy: 0.5)
        XCTAssertEqual(cards[2].frame.maxX, 360, accuracy: 0.5)
        XCTAssertEqual(cards[3].frame.minX, 0, accuracy: 0.5)
        XCTAssertEqual(cards[3].frame.minY, cards[0].frame.maxY + 12, accuracy: 0.5)
        XCTAssertEqual(grid.bounds.height, cards[4].frame.maxY, accuracy: 0.5)
        XCTAssertEqual(grid.minimumWidthBesideText, 3 * 174 + 2 * 12)

        // Right-to-left mirrors the columns, keeping the last row at the leading edge.
        grid.semanticContentAttribute = .forceRightToLeft
        grid.setNeedsLayout()
        grid.layoutIfNeeded()
        XCTAssertEqual(cards[0].frame.maxX, 360, accuracy: 0.5)
        XCTAssertEqual(cards[3].frame.maxX, 360, accuracy: 0.5)
    }

    @MainActor
    func testGridCardsZoomInADiagonalWaveFromTheLeadingCorner() {
        // A two-by-two grid in a window, so its animations are added to the cards' layers.
        let (grid, window) = hosted(WelcomeMedia.grid(items(4)).makeView())
        defer { window.isHidden = true }
        let cards = grid.subviews

        // Preparing hides every card at a reduced scale, without changing its layout.
        let frames = cards.map { $0.center }
        grid.prepareForEntrance()
        for card in cards {
            XCTAssertEqual(card.alpha, 0)
            XCTAssertLessThan(card.transform.a, 1)
        }
        XCTAssertEqual(cards.map { $0.center }, frames)

        // Playing leaves each card at rest, and starts cards on the same diagonal together.
        grid.playEntrance(reducingMotion: false)
        XCTAssertTrue(cards.allSatisfy { $0.alpha == 1 && $0.transform == .identity })
        let starts = cards.map { beginTime(of: $0, key: "opacity") }
        XCTAssertLessThan(starts[0], starts[1])
        XCTAssertEqual(starts[1], starts[2], accuracy: 0.001)
        XCTAssertLessThan(starts[2], starts[3])
    }

    @MainActor
    func testReduceMotionFadesTheGridInTogetherAtFullSize() {
        let (grid, window) = hosted(WelcomeMedia.grid(items(4)).makeView())
        defer { window.isHidden = true }
        let cards = grid.subviews

        // The cards skip the zoom, and fade in at the same moment.
        grid.prepareForEntrance()
        grid.playEntrance(reducingMotion: true)
        XCTAssertTrue(cards.allSatisfy { $0.transform == .identity && $0.alpha == 1 })
        XCTAssertNil(cards[0].layer.animation(forKey: "transform"))
        let starts = cards.map { beginTime(of: $0, key: "opacity") }
        XCTAssertEqual(starts.max()! - starts.min()!, 0, accuracy: 0.001)
    }

    @MainActor
    func testGridCardsReadAsOneElementInTheBodyColorByDefault() throws {
        var appearance = WelcomeAppearance()
        appearance.bodyColor = .systemPink
        let grid = WelcomeMedia.grid([
            WelcomeMediaItem(title: "Share", subtitle: "Make it a team effort", systemImage: "person.2"),
            WelcomeMediaItem(title: "Tinted", systemImage: "star", tintColor: .systemTeal)
        ]).makeView(appearance: appearance)

        // Each card's content is one VoiceOver stop, and an untinted image uses the body color.
        let cards = grid.subviews
        let contents = cards.map { ($0 as? WelcomeCellView)?.content }
        XCTAssertFalse(cards[0].isAccessibilityElement)
        XCTAssertTrue(contents[0]?.isAccessibilityElement ?? false)
        XCTAssertEqual(contents[0]?.accessibilityLabel, "Share, Make it a team effort")
        XCTAssertEqual(contents[1]?.accessibilityLabel, "Tinted")
        let images = cards.map { try? XCTUnwrap(descendants($0).compactMap { $0 as? UIImageView }.first) }
        XCTAssertEqual(images[0]?.tintColor, .systemPink)
        XCTAssertEqual(images[1]?.tintColor, .systemTeal)
    }

    // MARK: - List

    @MainActor
    func testListRowsGrowFromTheLeadingEdgeOneAfterAnother() throws {
        let (list, window) = hosted(WelcomeMedia.list(items(3)).makeView())
        defer { window.isHidden = true }
        let rows = list.subviews.compactMap { $0 as? WelcomeCellView }
        XCTAssertEqual(rows.count, 3)

        // Preparing collapses each background to a square at the leading edge, hiding the
        // content, while the rows themselves keep their full-width layout.
        list.prepareForEntrance()
        list.layoutIfNeeded()
        for row in rows {
            XCTAssertEqual(row.bounds.width, 320)
            XCTAssertEqual(row.backgroundView.frame, CGRect(x: 0, y: 0, width: row.bounds.height, height: row.bounds.height))
            XCTAssertEqual(row.backgroundView.alpha, 0)
            XCTAssertEqual(row.content.alpha, 0)
        }

        // Playing grows every background to the full width, a row at a time from the top,
        // with each row's content starting after its background.
        list.playEntrance(reducingMotion: false)
        for row in rows {
            XCTAssertEqual(row.backgroundView.frame, row.bounds)
            XCTAssertEqual(row.backgroundView.alpha, 1)
            XCTAssertEqual(row.content.alpha, 1)
            XCTAssertGreaterThan(beginTime(of: row.content, key: "opacity"),
                                 beginTime(of: row.backgroundView, key: "opacity"))
        }
        let starts = rows.map { beginTime(of: $0.backgroundView, key: "opacity") }
        XCTAssertLessThan(starts[0], starts[1])
        XCTAssertLessThan(starts[1], starts[2])
    }

    @MainActor
    func testCollapsedListRowSitsAtTheTrailingEdgeForRightToLeft() throws {
        let list = WelcomeMedia.list(items(1)).makeView()
        list.semanticContentAttribute = .forceRightToLeft
        let row = try XCTUnwrap(list.subviews.first as? WelcomeCellView)
        row.semanticContentAttribute = .forceRightToLeft
        list.frame = CGRect(x: 0, y: 0, width: 320, height: list.sizeThatFits(CGSize(width: 320, height: 1000)).height)
        list.prepareForEntrance()
        list.layoutIfNeeded()
        XCTAssertEqual(row.backgroundView.frame.maxX, 320, accuracy: 0.5)
        XCTAssertEqual(row.backgroundView.frame.width, row.bounds.height, accuracy: 0.5)
    }

    @MainActor
    func testReduceMotionShowsTheListAtFullWidthAndFadesItIn() throws {
        let (list, window) = hosted(WelcomeMedia.list(items(2)).makeView())
        defer { window.isHidden = true }
        let rows = list.subviews.compactMap { $0 as? WelcomeCellView }

        // The backgrounds are already full width as the rows fade in together.
        list.prepareForEntrance()
        list.layoutIfNeeded()
        list.playEntrance(reducingMotion: true)
        for row in rows {
            XCTAssertNil(row.backgroundView.layer.animation(forKey: "bounds.size"))
            XCTAssertEqual(row.backgroundView.frame, row.bounds)
            XCTAssertEqual(row.backgroundView.alpha, 1)
        }
    }

    @MainActor
    func testListTilesFollowTheTintUnlessTheItemHasItsOwn() throws {
        let (list, window) = hosted(WelcomeMedia.list([
            WelcomeMediaItem(title: "Files", subtitle: "Your documents", systemImage: "folder"),
            WelcomeMediaItem(title: "Photos", systemImage: "photo.fill", tintColor: .systemIndigo)
        ]).makeView())
        defer { window.isHidden = true }
        window.tintColor = .systemOrange

        // Each row's content is one VoiceOver stop, and an untinted tile follows the inherited tint.
        let rows = list.subviews.compactMap { $0 as? WelcomeCellView }
        XCTAssertEqual(rows[0].content.accessibilityLabel, "Files. Your documents")
        XCTAssertEqual(rows[1].content.accessibilityLabel, "Photos")
        let tiles = rows.map { descendants($0.content).compactMap { $0 as? UIImageView }.first }
        XCTAssertEqual(tiles[0]?.backgroundColor, .systemOrange)
        XCTAssertEqual(tiles[1]?.backgroundColor, .systemIndigo)
    }

    // MARK: - Custom Cells

    @MainActor
    func testGridAndListWrapCustomContentInStyledCardsAndRows() throws {
        var appearance = WelcomeAppearance()
        appearance.secondaryBackgroundColor = .systemGray5
        let tall = UILabel()
        tall.numberOfLines = 0
        tall.text = String(repeating: "Custom content that wraps. ", count: 6)
        let cells = [
            WelcomeCell(content: tall),
            WelcomeCell(content: UILabel(), backgroundColor: .systemIndigo, cornerRadius: 4)
        ]

        // A grid draws a card around each content view, in the appearance's color unless the
        // cell's style chooses, sized to the content at the card's width.
        let grid = WelcomeMedia.grid(cells, columns: 2).makeView(appearance: appearance)
        grid.frame = CGRect(x: 0, y: 0, width: 360, height: grid.sizeThatFits(CGSize(width: 360, height: 1000)).height)
        grid.layoutIfNeeded()
        let cards = grid.subviews.compactMap { $0 as? WelcomeCellView }
        XCTAssertEqual(cards.count, 2)
        XCTAssertTrue(cards[0].content === tall)
        XCTAssertEqual(cards[0].backgroundView.backgroundColor, .systemGray5)
        XCTAssertEqual(cards[0].backgroundView.layer.cornerRadius, 16)
        XCTAssertEqual(cards[1].backgroundView.backgroundColor, .systemIndigo)
        XCTAssertEqual(cards[1].backgroundView.layer.cornerRadius, 4)
        XCTAssertEqual(cards[0].backgroundView.frame, cards[0].bounds)
        XCTAssertEqual(tall.frame, cards[0].bounds)
        XCTAssertEqual(cards[0].frame.height, ceil(tall.sizeThatFits(CGSize(width: 174, height: 1000)).height), accuracy: 0.5)

        // A list draws a growable row around each content view, styled the same way.
        let list = WelcomeMedia.list(cells).makeView(appearance: appearance)
        list.frame = CGRect(x: 0, y: 0, width: 320, height: list.sizeThatFits(CGSize(width: 320, height: 1000)).height)
        list.layoutIfNeeded()
        let rows = list.subviews.compactMap { $0 as? WelcomeCellView }
        XCTAssertEqual(rows.count, 2)
        XCTAssertTrue(rows[0].content === tall)
        XCTAssertEqual(rows[0].backgroundView.backgroundColor, .systemGray5)
        XCTAssertEqual(rows[0].backgroundView.layer.cornerRadius, 17)
        XCTAssertEqual(rows[1].backgroundView.backgroundColor, .systemIndigo)
        XCTAssertEqual(rows[1].backgroundView.layer.cornerRadius, 4)
        XCTAssertEqual(tall.frame, rows[0].bounds)
    }

    @MainActor
    func testCustomListContentFadesInOverItsGrowingRow() throws {
        let content = UILabel()
        content.text = "Custom"
        let (list, window) = hosted(WelcomeMedia.list([WelcomeCell(content: content)]).makeView())
        defer { window.isHidden = true }
        let row = try XCTUnwrap(list.subviews.first as? WelcomeCellView)

        // The custom content is hidden with the row, and both animate in with the entrance.
        list.prepareForEntrance()
        XCTAssertEqual(content.alpha, 0)
        XCTAssertTrue(row.isCollapsed)
        list.playEntrance(reducingMotion: false)
        XCTAssertNotNil(content.layer.animation(forKey: "opacity"))
        XCTAssertNotNil(row.backgroundView.layer.animation(forKey: "opacity"))
        XCTAssertFalse(row.isCollapsed)
    }

    @MainActor
    func testStyledFactoryReceivesTheFlowsAppearance() {
        var appearance = WelcomeAppearance()
        appearance.secondaryBackgroundColor = .systemTeal
        var received: WelcomeAppearance?
        let media = WelcomeMedia(styledBy: { appearance in
            received = appearance
            return WelcomeListView(cells: [], appearance: appearance)
        })
        XCTAssertTrue(media.makeView(appearance: appearance) is WelcomeListView)
        XCTAssertEqual(received?.secondaryBackgroundColor, .systemTeal)
    }

    // MARK: - Example Card Fan

    @MainActor
    func testCardFanTucksTheRearCardsBehindTheUprightFrontCardUntilItPlays() throws {
        let (fan, window) = hosted(SampleCardsView(), height: 240)
        defer { window.isHidden = true }
        let fanView = try XCTUnwrap(fan as? SampleCardsView)
        let cards = fan.subviews.compactMap { $0 as? SampleCardView }
        let (left, right, front) = (cards[0], cards[1], cards[2])

        // Record the resting fan, and an overlap answer that depends on the rear cards' tilt.
        let restingBounds = fanView.contentBounds
        let restingCenters = cards.map(\.center)
        let corner = CGRect(x: left.frame.minX, y: left.frame.maxY - 4, width: 4, height: 4)
        let cornerOverlap = fan.contentIntersects(corner)

        // Preparing hides every card, and squares the rear cards up behind the front card.
        fan.prepareForEntrance()
        fan.layoutIfNeeded()
        XCTAssertTrue(cards.allSatisfy { $0.alpha == 0 })
        XCTAssertEqual(left.center, front.center)
        XCTAssertEqual(right.center, front.center)
        XCTAssertEqual(left.transform, .identity)

        // The page's layout queries keep using the resting fan meanwhile.
        XCTAssertEqual(fanView.contentBounds, restingBounds)
        XCTAssertEqual(fan.contentIntersects(corner), cornerOverlap)

        // Playing fans the rear cards out to their tilt, leaving the front card upright.
        fan.playEntrance(reducingMotion: false)
        XCTAssertTrue(cards.allSatisfy { $0.alpha == 1 })
        XCTAssertEqual(cards.map(\.center), restingCenters)
        XCTAssertNotEqual(left.transform, .identity)
        XCTAssertNotEqual(right.transform, .identity)
        XCTAssertEqual(front.transform, .identity)
        XCTAssertNil(front.layer.animation(forKey: "transform"))
        XCTAssertLessThan(beginTime(of: front, key: "opacity"), beginTime(of: left, key: "opacity"))
        XCTAssertLessThan(beginTime(of: left, key: "opacity"), beginTime(of: right, key: "opacity"))
    }

    // MARK: - Helpers

    /// A two-page flow that has appeared and settled on its first page, with media on its second.
    @MainActor
    private func settledFlow(secondMedia: EntranceMediaView) throws
        -> (WelcomeViewController, ViewHost, WelcomePagingView) {
        let controller = WelcomeViewController(pages: [
            informationPage("first"), informationPage("second", media: WelcomeMedia { secondMedia })
        ], entrance: nil)
        let host = ViewHost(controller)
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)
        appear(controller)
        pages.scrollViewDidEndDecelerating(pages)
        return (controller, host, pages)
    }

    /// Items numbered in reading order, each with a subtitle and an SF Symbol.
    @MainActor
    private func items(_ count: Int) -> [WelcomeMediaItem] {
        (0..<count).map { WelcomeMediaItem(title: "Item \($0)", subtitle: "Detail \($0)", systemImage: "star") }
    }

    /// Lays out media in a visible window, so the entrance's animations are added to its layers.
    @MainActor
    private func hosted(_ media: any WelcomeMediaView, height: CGFloat? = nil) -> (any WelcomeMediaView, UIWindow) {
        let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 390, height: 844))
        window.isHidden = false
        window.addSubview(media)
        let fittingHeight = height ?? media.sizeThatFits(CGSize(width: 320, height: CGFloat.greatestFiniteMagnitude)).height
        media.frame = CGRect(x: 0, y: 0, width: 320, height: fittingHeight)
        media.layoutIfNeeded()
        return (media, window)
    }

    /// When a view's animation for a key path starts, in media time.
    @MainActor
    private func beginTime(of view: UIView, key: String) -> CFTimeInterval {
        guard let animation = view.layer.animation(forKey: key) else {
            XCTFail("\(view) has no \(key) animation")
            return 0
        }
        return animation.beginTime
    }
}

/// Records its entrance calls alongside its activation, standing in for a host's animated media.
@MainActor
private final class EntranceMediaView: UIView, WelcomeMediaView {

    private(set) var revealTime: CFTimeInterval?
    private(set) var events: [String] = []
    private(set) var reducingMotion: Bool?

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        CGSize(width: size.width, height: 100)
    }

    func didBecomeActive() {
        events.append("active")
    }

    func didResignActive() {
        events.append("inactive")
    }

    func prepareForEntrance() {
        events.append("prepare")
    }

    func playEntrance(reducingMotion: Bool) {
        revealTime = CACurrentMediaTime()
        events.append("play")
        self.reducingMotion = reducingMotion
    }
}
