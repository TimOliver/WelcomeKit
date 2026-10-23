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
        content.activate(animatingEntrance: false)
        XCTAssertEqual(media.events, ["prepare", "active", "play"])
        XCTAssertEqual(media.reducingMotion, UIAccessibility.isReduceMotionEnabled)

        // Returning to the page later doesn't replay it.
        content.deactivate()
        content.activate(animatingEntrance: false)
        XCTAssertEqual(media.events, ["prepare", "active", "play", "inactive", "active"])
    }

    @MainActor
    func testMediaWithoutAnEntranceIsLeftAlone() {
        // Media that implements neither requirement uses the protocol's empty defaults.
        let media = LifecycleMediaView()
        let content = WelcomePageContentView(page: informationPage("media", media: WelcomeMedia { media }),
                                             appearance: WelcomeAppearance()) { _, _ in }
        content.activate(animatingEntrance: false)
        XCTAssertTrue(media.isActive)
        XCTAssertEqual(media.alpha, 1)
    }

    // MARK: - Grid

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

        // Each card is one VoiceOver stop, and an untinted image uses the body color.
        let cards = grid.subviews
        XCTAssertTrue(cards[0].isAccessibilityElement)
        XCTAssertEqual(cards[0].accessibilityLabel, "Share, Make it a team effort")
        XCTAssertEqual(cards[1].accessibilityLabel, "Tinted")
        let images = cards.map { try? XCTUnwrap(descendants($0).compactMap { $0 as? UIImageView }.first) }
        XCTAssertEqual(images[0]?.tintColor, .systemPink)
        XCTAssertEqual(images[1]?.tintColor, .systemTeal)
    }

    // MARK: - List

    @MainActor
    func testListRowsGrowFromTheLeadingEdgeOneAfterAnother() throws {
        let (list, window) = hosted(WelcomeMedia.list(items(3)).makeView())
        defer { window.isHidden = true }
        let rows = list.subviews.compactMap { $0 as? WelcomeListRowView }
        XCTAssertEqual(rows.count, 3)

        // Preparing collapses each background to a square at the leading edge, hiding the
        // content, while the rows themselves keep their full-width layout.
        list.prepareForEntrance()
        list.layoutIfNeeded()
        for row in rows {
            XCTAssertEqual(row.bounds.width, 320)
            XCTAssertEqual(row.backgroundView.frame, CGRect(x: 0, y: 0, width: row.bounds.height, height: row.bounds.height))
            XCTAssertEqual(row.backgroundView.alpha, 0)
            XCTAssertTrue(row.contentViews.allSatisfy { $0.alpha == 0 })
        }

        // Playing grows every background to the full width, a row at a time from the top,
        // with each row's content starting after its background.
        list.playEntrance(reducingMotion: false)
        for row in rows {
            XCTAssertEqual(row.backgroundView.frame, row.bounds)
            XCTAssertEqual(row.backgroundView.alpha, 1)
            XCTAssertTrue(row.contentViews.allSatisfy { $0.alpha == 1 })
            XCTAssertGreaterThan(beginTime(of: row.contentViews[1], key: "opacity"),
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
        let row = try XCTUnwrap(list.subviews.first as? WelcomeListRowView)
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
        let rows = list.subviews.compactMap { $0 as? WelcomeListRowView }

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
            WelcomeMediaItem(title: "Links", systemImage: "link", tintColor: .systemGreen)
        ]).makeView())
        defer { window.isHidden = true }
        window.tintColor = .systemOrange

        // Each row is one VoiceOver stop, and an untinted tile follows the inherited tint.
        let rows = list.subviews.compactMap { $0 as? WelcomeListRowView }
        XCTAssertEqual(rows[0].accessibilityLabel, "Files. Your documents")
        XCTAssertEqual(rows[1].accessibilityLabel, "Links")
        XCTAssertEqual(rows[0].contentViews[0].backgroundColor, .systemOrange)
        XCTAssertEqual(rows[1].contentViews[0].backgroundColor, .systemGreen)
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
        events.append("play")
        self.reducingMotion = reducingMotion
    }
}
