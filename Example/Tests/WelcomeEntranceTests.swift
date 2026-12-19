import UIKit
import XCTest
@testable import WelcomeKit

/// Multiline headings and the first page's one-time entrance.
final class WelcomeEntranceTests: XCTestCase {

    @MainActor
    func testEntranceDelayHoldsThePageMediaAndFooterOnlyOnFirstAppearance() async throws {
        guard !UIAccessibility.isVoiceOverRunning else {
            throw XCTSkip("VoiceOver skips the entrance delay.")
        }
        XCTAssertEqual(WelcomeEntrance.standard.delay, 0)
        let media = LifecycleMediaView()
        let controller = WelcomeViewController(
            pages: [informationPage("first", media: WelcomeMedia { media }), informationPage("second")],
            entrance: WelcomeEntrance(delay: 0.1, duration: 0, stagger: 0)
        )
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)
        let title: UILabel = try find("welcome.title.first.0", in: controller.view)
        let primary = try primaryButton(in: controller)
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)

        let start = CACurrentMediaTime()
        var activatedAt: CFTimeInterval?
        media.onActive = { activatedAt = CACurrentMediaTime() }
        appear(controller)
        XCTAssertFalse(media.isActive)
        XCTAssertFalse(pages.isUserInteractionEnabled)
        XCTAssertEqual(title.alpha, 0)
        XCTAssertEqual(primary.alpha, 0)

        for _ in 0..<40 where !media.isActive {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(activatedAt) - start, 0.1)
        XCTAssertTrue(pages.isUserInteractionEnabled)
        XCTAssertEqual(title.alpha, 1)
        XCTAssertEqual(primary.alpha, 1)

        disappear(controller)
        appear(controller)
        XCTAssertTrue(media.isActive)
    }

    @MainActor
    func testDisappearingDuringTheEntranceDelayCancelsActivation() async throws {
        guard !UIAccessibility.isVoiceOverRunning else {
            throw XCTSkip("VoiceOver skips the entrance delay.")
        }
        let media = LifecycleMediaView()
        let controller = WelcomeViewController(
            pages: [informationPage("first", media: WelcomeMedia { media })],
            entrance: WelcomeEntrance(delay: 0.05)
        )
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)
        media.onActive = { XCTFail("The page should stay inactive after disappearing.") }
        appear(controller)
        disappear(controller)
        try await Task.sleep(nanoseconds: 150_000_000)
        XCTAssertFalse(media.isActive)
    }

    @MainActor
    func testMultilineTitleIsOneHeadingWithALabelPerLine() throws {
        // A single page whose two-line attributed title colors its second line.
        let title = NSMutableAttributedString(string: "Welcome to\nWelcomeKit")
        title.addAttribute(.foregroundColor, value: UIColor.systemOrange,
                           range: (title.string as NSString).range(of: "WelcomeKit"))
        let controller = WelcomeViewController(pages: [
            WelcomePage(id: "welcome", title: .attributed(title))
        ], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)

        // VoiceOver reads the lines together as one heading.
        let heading: UIView = try find("welcome.title.welcome", in: controller.view)
        XCTAssertTrue(heading.isAccessibilityElement)
        XCTAssertTrue(heading.accessibilityTraits.contains(.header))
        XCTAssertEqual(heading.accessibilityLabel, "Welcome to WelcomeKit")

        // Each line keeps its own attributes and sits directly below the previous one.
        let first: UILabel = try find("welcome.title.welcome.0", in: controller.view)
        let second: UILabel = try find("welcome.title.welcome.1", in: controller.view)
        XCTAssertEqual(first.text, "Welcome to")
        XCTAssertEqual(second.text, "WelcomeKit")
        XCTAssertEqual(second.attributedText?.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? UIColor,
                       .systemOrange)
        XCTAssertGreaterThan(first.bounds.height, 0)
        XCTAssertEqual(second.frame.minY, first.frame.maxY, accuracy: 0.5)
    }

    @MainActor
    func testEntranceHidesTheFirstPageUntilItSettlesThenRestoresIt() async throws {
        guard !UIAccessibility.isVoiceOverRunning else {
            throw XCTSkip("The entrance animation is skipped while VoiceOver is running.")
        }

        // Two pages with a brief entrance, in a host attached to a window.
        let controller = WelcomeViewController(
            pages: [informationPage("first"), informationPage("second")],
            entrance: WelcomeEntrance(duration: 0.05, stagger: 0.01)
        )
        let host = ViewHost(controller, attachesToWindow: true)
        defer { host.close() }
        layout(controller)

        // Find the first page's title line and the footer controls.
        let scroll: UIScrollView = try find("welcome.content.first", in: controller.view)
        let page = try XCTUnwrap(scroll.superview)
        let line: UILabel = try find("welcome.title.first.0", in: controller.view)
        let primary = try primaryButton(in: controller)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        let skip = try navigationButton("welcome.skip", in: controller)

        // Before the page settles, its elements are hidden beneath the blur, and the footer is
        // hidden along with Skip.
        XCTAssertEqual(line.alpha, 0)
        XCTAssertEqual(isBlurred(line), !UIAccessibility.isReduceMotionEnabled)
        XCTAssertFalse(descendants(page).contains { $0 is UIVisualEffectView })
        XCTAssertEqual(primary.alpha, 0)
        XCTAssertEqual(progress.alpha, 0)
        XCTAssertEqual(skip.alpha, 0)

        // Once it settles, every element returns to rest, its blur is removed, and the footer appears.
        appear(controller)
        for _ in 0..<40 where isBlurred(line) || line.alpha < 1 || primary.alpha < 1 {
            try await Task.sleep(nanoseconds: 50_000_000)
        }
        XCTAssertEqual(line.alpha, 1)
        XCTAssertEqual(line.transform, .identity)
        XCTAssertFalse(isBlurred(line))
        XCTAssertTrue(line.layer.filters?.isEmpty ?? true)
        XCTAssertEqual(primary.alpha, 1)
        XCTAssertEqual(progress.alpha, 1)
        XCTAssertEqual(skip.alpha, 1)
    }

    @MainActor
    func testEntranceBlursEachElementOnItsOwnLayer() throws {
        guard !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isReduceMotionEnabled else {
            throw XCTSkip("The entrance blur is skipped while VoiceOver or Reduce Motion is on.")
        }

        // A page with a two-line title and a body, under a long entrance.
        let controller = WelcomeViewController(
            pages: [WelcomePage(id: "first", title: "Welcome to\nWelcomeKit", body: "Make yourself at home.")],
            entrance: WelcomeEntrance(duration: 5)
        )
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)

        // Each title line and the body is blurred individually, not through their shared container.
        let first: UILabel = try find("welcome.title.first.0", in: controller.view)
        let second: UILabel = try find("welcome.title.first.1", in: controller.view)
        let body = try XCTUnwrap(descendants(controller.view).compactMap { $0 as? UILabel }
            .first { $0.text == "Make yourself at home." })
        for element in [first, second, body] {
            XCTAssertTrue(isBlurred(element))
        }
        XCTAssertFalse(isBlurred(try XCTUnwrap(first.superview)))
    }

    @MainActor
    func testEntranceWithoutABlurRadiusLeavesElementsSharp() throws {
        guard !UIAccessibility.isVoiceOverRunning else {
            throw XCTSkip("The entrance animation is skipped while VoiceOver is running.")
        }

        // A long entrance with no blur radius.
        let controller = WelcomeViewController(
            pages: [informationPage("first")],
            entrance: WelcomeEntrance(duration: 5, blurRadius: 0)
        )
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)

        // The title line starts hidden but unblurred.
        let line: UILabel = try find("welcome.title.first.0", in: controller.view)
        XCTAssertEqual(line.alpha, 0)
        XCTAssertFalse(isBlurred(line))
    }

    /// Swiping suspends playback while the original blur and fade keep running, even on a quick return.
    @MainActor
    func testSwipingKeepsTheFirstPageEntranceRunning() async throws {
        guard !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isReduceMotionEnabled else {
            throw XCTSkip("This test needs the first page's blur.")
        }
        let media = LifecycleMediaView()
        let controller = WelcomeViewController(
            pages: [informationPage("first", media: WelcomeMedia { media }), informationPage("second")],
            entrance: WelcomeEntrance(duration: 2, stagger: 0)
        )
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller)
        let pages: WelcomePagingView = try find("welcome.pages", in: controller.view)
        let line: UILabel = try find("welcome.title.first.0", in: controller.view)

        /// Read the radius on screen. The model layer already holds the final radius of zero.
        func visibleRadius() throws -> CGFloat {
            let filter = try XCTUnwrap(line.layer.presentation()?.filters?.first as? NSObject)
            return try XCTUnwrap(filter.value(forKey: "inputRadius") as? CGFloat)
        }

        // Drag, spring back, then swipe all the way to page two and back.
        try await Task.sleep(nanoseconds: 100_000_000)
        var radius = try visibleRadius()
        for destination in [0, 1, 0] {
            pages.scrollViewWillBeginDragging(pages)
            pages.contentOffset.x = pages.bounds.width * 0.4
            XCTAssertFalse(media.isActive)
            XCTAssertTrue(isBlurred(line))
            let before = try XCTUnwrap(line.layer.presentation()).opacity
            try await Task.sleep(nanoseconds: 100_000_000)
            XCTAssertGreaterThan(try XCTUnwrap(line.layer.presentation()).opacity, before)
            let nextRadius = try visibleRadius()
            XCTAssertLessThan(nextRadius, radius)
            XCTAssertGreaterThan(nextRadius, 0)
            radius = nextRadius

            pages.scroll(toPage: destination)
            pages.scrollViewDidEndDecelerating(pages)
            XCTAssertEqual(media.isActive, destination == 0)
            XCTAssertNotNil(line.layer.animation(forKey: "filters.gaussianBlur.inputRadius"))
        }

        // Dismissing mid-drag must still clean up a running entrance.
        pages.scrollViewWillBeginDragging(pages)
        await host.dismiss()
        XCTAssertFalse(isBlurred(line))
    }

    @MainActor
    func testLeavingTheFirstPageDuringItsEntranceRemovesItsBlur() throws {
        guard !UIAccessibility.isVoiceOverRunning, !UIAccessibility.isReduceMotionEnabled else {
            throw XCTSkip("The entrance blur is skipped while VoiceOver or Reduce Motion is on.")
        }

        // Two pages whose long entrance has started.
        let controller = WelcomeViewController(
            pages: [informationPage("first"), informationPage("second")],
            entrance: WelcomeEntrance(duration: 5)
        )
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)
        appear(controller)

        // The title line is blurred while the entrance runs.
        let line: UILabel = try find("welcome.title.first.0", in: controller.view)
        XCTAssertTrue(isBlurred(line))

        // Disappearing mid-entrance removes the blur and leaves the line fully visible.
        disappear(controller)
        XCTAssertFalse(isBlurred(line))
        XCTAssertTrue(line.layer.filters?.isEmpty ?? true)
        XCTAssertEqual(line.alpha, 1)
    }

    /// Skip gets a head start while Continue and the page indicator keep their shared fade.
    @MainActor
    func testSkipStartsFadingBeforeContinueAndThePageIndicator() async throws {
        guard !UIAccessibility.isVoiceOverRunning else {
            throw XCTSkip("VoiceOver skips the controls' entrance.")
        }
        let controller = WelcomeViewController(pages: [informationPage("first"), informationPage("second")])
        let host = try ModalHost()
        defer { host.close() }
        await host.present(controller)
        let primary = try primaryButton(in: controller)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        let skip = try navigationButton("welcome.skip", in: controller)

        if !UIAccessibility.isReduceMotionEnabled {
            for _ in 0..<100 where skip.layer.animation(forKey: "opacity") == nil {
                try await Task.sleep(nanoseconds: 20_000_000)
            }
            XCTAssertFalse(skip.isHidden)
            XCTAssertEqual(primary.alpha, 0)
            XCTAssertEqual(progress.alpha, 0)
        }
        for _ in 0..<100 where primary.layer.animation(forKey: "opacity") == nil {
            try await Task.sleep(nanoseconds: 20_000_000)
        }
        // Reduce Motion caps the whole entrance at a short fade.
        let duration = UIAccessibility.isReduceMotionEnabled ? 0.4 : 0.9
        for control in [primary, progress, skip] {
            let fade = try XCTUnwrap(control.layer.animation(forKey: "opacity"), control.accessibilityIdentifier ?? "")
            XCTAssertEqual(fade.duration, duration, accuracy: 0.001)
        }
        // In a linear fade, the opacity difference tells us how much earlier Skip started.
        let skipAlpha = try XCTUnwrap(skip.layer.presentation()).opacity
        let primaryAlpha = try XCTUnwrap(primary.layer.presentation()).opacity
        let lead = Double(skipAlpha - primaryAlpha) * duration
        XCTAssertEqual(lead, UIAccessibility.isReduceMotionEnabled ? 0 : 0.17, accuracy: 0.04)
    }

    @MainActor
    func testLeavingTheFirstPageDuringItsEntranceShowsTheFooterImmediately() throws {
        guard !UIAccessibility.isVoiceOverRunning else {
            throw XCTSkip("The entrance animation is skipped while VoiceOver is running.")
        }

        // Two pages whose long entrance has started.
        let controller = WelcomeViewController(
            pages: [informationPage("first"), informationPage("second")],
            entrance: WelcomeEntrance(duration: 5)
        )
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)
        appear(controller)

        // The footer is hidden while the entrance runs.
        let primary = try primaryButton(in: controller)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        XCTAssertEqual(primary.alpha, 0)
        XCTAssertEqual(progress.alpha, 0)

        // Disappearing mid-entrance shows the footer at once.
        disappear(controller)
        XCTAssertEqual(primary.alpha, 1)
        XCTAssertEqual(progress.alpha, 1)
    }

    @MainActor
    func testFirstPageIsVisibleWithoutAnEntrance() throws {
        // A single page with the entrance turned off.
        let controller = WelcomeViewController(pages: [informationPage("first")], entrance: nil)
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)

        // The page and footer are visible and sharp from the start, with no blur views.
        let scroll: UIScrollView = try find("welcome.content.first", in: controller.view)
        let page = try XCTUnwrap(scroll.superview)
        let line: UILabel = try find("welcome.title.first.0", in: controller.view)
        let primary = try primaryButton(in: controller)
        XCTAssertEqual(line.alpha, 1)
        XCTAssertEqual(primary.alpha, 1)
        XCTAssertFalse(isBlurred(line))
        XCTAssertFalse(descendants(page).contains { $0 is UIVisualEffectView })
    }

    @MainActor
    func testInstantEntranceShowsTheFooterAsThePageSettles() throws {
        guard !UIAccessibility.isVoiceOverRunning else {
            throw XCTSkip("The entrance animation is skipped while VoiceOver is running.")
        }

        // An entrance with no duration or stagger finishes as soon as it starts.
        let controller = WelcomeViewController(pages: [informationPage("first"), informationPage("second")],
                                               entrance: WelcomeEntrance(duration: 0, stagger: 0))
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)

        // The footer starts hidden for the entrance, then appears without waiting for a fade.
        let primary = try primaryButton(in: controller)
        XCTAssertEqual(primary.alpha, 0)
        appear(controller)
        XCTAssertEqual(primary.alpha, 1)
    }

    @MainActor
    func testEntranceBlursOutsideTheMediaMask() throws {
        let icon = LifecycleMediaView()
        icon.width = { _ in 120 }
        icon.clipsToBounds = true
        icon.layer.cornerRadius = 27
        let page = informationPage("icon", media: WelcomeMedia { icon })
        let composition = WelcomePageComposition(page: page, appearance: WelcomeAppearance()) { _, _ in }
        let animator = WelcomePageEntranceAnimator()
        animator.isVoiceOverRunning = { false }
        animator.isReduceMotionEnabled = { false }
        let elements = composition.entranceElementViews()
        animator.prepare(.standard, elements: elements)
        let outer = try XCTUnwrap(elements.first)
        _ = composition.layout(in: CGSize(width: 360, height: 600), sideBySide: false, applyingFor: .rightToLeft)

        XCTAssertTrue(icon.superview === outer)
        XCTAssertEqual(outer.bounds.size, CGSize(width: 120, height: 120))
        XCTAssertNotEqual(outer.transform, .identity)
        XCTAssertEqual(icon.transform, .identity)
        XCTAssertEqual(icon.frame, outer.bounds)
        XCTAssertFalse(outer.clipsToBounds)
        XCTAssertTrue(isBlurred(outer))
        XCTAssertFalse(isBlurred(icon))
        XCTAssertEqual(outer.alpha, 0)
        XCTAssertEqual(icon.alpha, 1)

        animator.finish()
        XCTAssertFalse(isBlurred(outer))
        XCTAssertEqual(outer.alpha, 1)
        XCTAssertTrue(icon.clipsToBounds)
        XCTAssertEqual(icon.layer.cornerRadius, 27)
    }

    /// An accessibility change during the launch delay should produce only a fade.
    @MainActor
    func testEnablingReduceMotionAfterPreparationClearsTravelAndBlur() {
        let page = UIView()
        let element = UIView()
        page.addSubview(element)
        let animator = WelcomePageEntranceAnimator()
        animator.isVoiceOverRunning = { false }
        animator.isReduceMotionEnabled = { false }
        animator.prepare(.standard, elements: [element])
        defer { animator.finish() }

        animator.isReduceMotionEnabled = { true }
        XCTAssertEqual(animator.start(in: page), 0.4, accuracy: 0.001)
        XCTAssertEqual(element.transform, .identity)
        XCTAssertTrue(element.layer.filters?.isEmpty ?? true)
    }

    @MainActor
    func testReduceMotionEntranceOnlyFadesTheElementsIn() {
        // Two elements prepared for an entrance with Reduce Motion on.
        let page = UIView()
        let elements = [UIView(), UIView()]
        elements.forEach(page.addSubview)
        let animator = WelcomePageEntranceAnimator()
        animator.isVoiceOverRunning = { false }
        animator.isReduceMotionEnabled = { true }
        animator.prepare(.standard, elements: elements)

        // They start hidden, but in place and sharp, since only the fade remains.
        for element in elements {
            XCTAssertEqual(element.alpha, 0)
            XCTAssertEqual(element.transform, .identity)
            XCTAssertTrue(element.layer.filters?.isEmpty ?? true)
        }

        // The fade is short and plays every element together, without a stagger.
        XCTAssertEqual(animator.start(in: page), 0.4, accuracy: 0.001)
        XCTAssertTrue(animator.isAnimating)
        animator.finish()
        XCTAssertTrue(elements.allSatisfy { $0.alpha == 1 && $0.transform == .identity })
    }

    @MainActor
    func testVoiceOverSkipsTheEntranceSoTheHeadingCanTakeFocus() {
        // With VoiceOver running, preparing leaves the elements visible.
        let page = UIView()
        let element = UIView()
        page.addSubview(element)
        let animator = WelcomePageEntranceAnimator()
        animator.isVoiceOverRunning = { true }
        animator.prepare(.standard, elements: [element])
        XCTAssertEqual(element.alpha, 1)
        XCTAssertEqual(animator.start(in: page), 0)

        // VoiceOver starting after the page was prepared reveals it at once instead of animating.
        let latecomer = WelcomePageEntranceAnimator()
        latecomer.isVoiceOverRunning = { false }
        latecomer.prepare(.standard, elements: [element])
        XCTAssertEqual(element.alpha, 0)
        latecomer.isVoiceOverRunning = { true }
        XCTAssertEqual(latecomer.start(in: page), 0)
        XCTAssertFalse(latecomer.isAnimating)
        XCTAssertEqual(element.alpha, 1)
        XCTAssertEqual(element.transform, .identity)
    }

    @MainActor
    func testEntrancePlaysOnlyOnce() {
        // A prepared element animates the first time, and is left visible after that.
        let page = UIView()
        let element = UIView()
        page.addSubview(element)
        let animator = WelcomePageEntranceAnimator()
        animator.isVoiceOverRunning = { false }
        animator.isReduceMotionEnabled = { false }
        animator.prepare(.standard, elements: [element])
        XCTAssertGreaterThan(animator.start(in: page), 0)
        animator.finish()
        XCTAssertEqual(animator.start(in: page), 0)
        XCTAssertFalse(animator.isAnimating)
        XCTAssertEqual(element.alpha, 1)
        XCTAssertEqual(element.transform, .identity)
    }

    @MainActor
    func testEntranceWithoutTravelStillFadesEachElementIn() async throws {
        // Two elements in a window on the app's scene, so their animations really run, prepared
        // for a long entrance that fades without moving.
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
        window.isHidden = false
        defer { window.isHidden = true }
        let elements = [UIView(), UIView()]
        elements.forEach(window.addSubview)
        let animator = WelcomePageEntranceAnimator()
        animator.isVoiceOverRunning = { false }
        animator.isReduceMotionEnabled = { false }
        animator.prepare(WelcomeEntrance(duration: 5, travel: 0), elements: elements)

        // With nothing to move, the fades alone carry the entrance, so it is still running
        // shortly after it starts rather than ending at once.
        XCTAssertGreaterThan(animator.start(in: window), 5)
        try await Task.sleep(nanoseconds: 100_000_000)
        XCTAssertTrue(animator.isAnimating)
        XCTAssertLessThan(elements[1].layer.presentation()?.opacity ?? 1, 0.5)
        animator.finish()
    }

    @MainActor
    func testReturningToTheFirstPageDoesNotReplayItsEntrance() throws {
        guard !UIAccessibility.isVoiceOverRunning else {
            throw XCTSkip("The entrance animation is skipped while VoiceOver is running.")
        }

        // The first page's long entrance starts, then the flow disappears and comes back.
        let controller = WelcomeViewController(
            pages: [informationPage("first"), informationPage("second")],
            entrance: WelcomeEntrance(duration: 5)
        )
        let host = ViewHost(controller)
        defer { host.close() }
        layout(controller)
        appear(controller)
        let line: UILabel = try find("welcome.title.first.0", in: controller.view)
        XCTAssertNotNil(line.layer.animation(forKey: "opacity"))
        disappear(controller)

        // Activating the page again leaves it visible rather than hiding and animating it.
        appear(controller)
        XCTAssertEqual(line.alpha, 1)
        XCTAssertEqual(line.transform, .identity)
        XCTAssertNil(line.layer.animation(forKey: "opacity"))
        XCTAssertFalse(isBlurred(line))
    }

    @MainActor
    func testEntranceAnimatorDoesNothingWithoutPreparedElements() {
        let page = UIView()

        // Starting without a prepared entrance plays nothing.
        let unprepared = WelcomePageEntranceAnimator()
        unprepared.isVoiceOverRunning = { false }
        XCTAssertEqual(unprepared.start(in: page), 0)
        XCTAssertFalse(unprepared.isAnimating)

        // A page without elements has nothing to reveal, and its entrance is used up either way.
        let empty = WelcomePageEntranceAnimator()
        empty.isVoiceOverRunning = { false }
        empty.prepare(.standard, elements: [])
        XCTAssertEqual(empty.start(in: page), 0)
        XCTAssertFalse(empty.isAnimating)
        XCTAssertEqual(empty.start(in: page), 0)
    }

    /// Whether a view carries a layer filter, which is how the entrance blurs each element.
    @MainActor
    private func isBlurred(_ view: UIView) -> Bool {
        !(view.layer.filters ?? []).isEmpty
    }
}
