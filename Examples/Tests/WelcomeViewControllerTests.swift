import UIKit
import XCTest
@testable import WelcomeKit

final class WelcomeViewControllerTests: XCTestCase {

    // MARK: - Navigation & Outcomes

    @MainActor
    func testRenderedAnswersSurviveNavigationAndCellReloadingAcrossOptionPages() throws {
        var outcomes: [WelcomeOutcome] = []
        let controller = try WelcomeViewController(pages: [
            optionsPage("library", choices: [
                WelcomeOption(id: "sync", title: "Sync", initiallySelected: true),
                WelcomeOption(id: "samples", title: "Samples")
            ]),
            informationPage("information"),
            optionsPage("privacy", choices: [WelcomeOption(id: "analytics", title: "Analytics")]),
            informationPage("finish")
        ]) { outcomes.append($0) }
        let host = ViewHost(controller)
        defer { host.close() }

        let initialSync: UIControl = try find("welcome.option.library.sync", in: controller.view)
        XCTAssertTrue(initialSync.isSelected)
        initialSync.sendActions(for: .touchUpInside)
        XCTAssertFalse(initialSync.isSelected)
        let samples: UIControl = try find("welcome.option.library.samples", in: controller.view)
        XCTAssertFalse(samples.isSelected)
        XCTAssertTrue(samples.accessibilityActivate())
        XCTAssertTrue(samples.isSelected)
        XCTAssertTrue(samples.accessibilityTraits.contains(.selected))
        XCTAssertTrue(outcomes.isEmpty)

        try tap("welcome.primary", in: controller)
        XCTAssertEqual(controller.currentPageID, "information")
        try tap("welcome.primary", in: controller)
        XCTAssertEqual(controller.currentPageID, "privacy")
        let analytics: UIControl = try find("welcome.option.privacy.analytics", in: controller.view)
        analytics.sendActions(for: .touchUpInside)
        XCTAssertTrue(analytics.isSelected)
        try tap("welcome.primary", in: controller)
        XCTAssertEqual(controller.currentPageID, "finish")

        // Recreate rendered cells so restoration cannot depend on old option views.
        let collection: UICollectionView = try find("welcome.pages", in: controller.view)
        collection.reloadData()
        layout(controller)
        try tap("welcome.back", in: controller)
        let restoredAnalytics: UIControl = try find("welcome.option.privacy.analytics", in: controller.view)
        XCTAssertTrue(restoredAnalytics.isSelected)
        try tap("welcome.back", in: controller)
        try tap("welcome.back", in: controller)
        let restoredSync: UIControl = try find("welcome.option.library.sync", in: controller.view)
        let restoredSamples: UIControl = try find("welcome.option.library.samples", in: controller.view)
        XCTAssertFalse(restoredSync.isSelected)
        XCTAssertTrue(restoredSamples.isSelected)
        restoredSamples.sendActions(for: .touchUpInside)

        try tap("welcome.primary", in: controller)
        try tap("welcome.primary", in: controller)
        try tap("welcome.primary", in: controller)
        XCTAssertTrue(outcomes.isEmpty)
        try tap("welcome.primary", in: controller)

        XCTAssertEqual(outcomes, [.completed(WelcomeAnswers(values: [
            "library": ["sync": false, "samples": false],
            "privacy": ["analytics": true]
        ]))])
        XCTAssertTrue(controller.parent === host.container)
        XCTAssertTrue(controller.view.superview === host.container.view)
        XCTAssertFalse(collection.isUserInteractionEnabled)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        XCTAssertFalse(primary.isEnabled)
        primary.sendActions(for: .touchUpInside)
        XCTAssertEqual(outcomes.count, 1)
    }

    @MainActor
    func testSkipDiscardsPendingEditsAndReportsOneOutcome() throws {
        var outcomes: [WelcomeOutcome] = []
        let controller = try WelcomeViewController(pages: [
            optionsPage("privacy", choices: [WelcomeOption(id: "analytics", title: "Analytics")]),
            informationPage("finish")
        ]) { outcomes.append($0) }
        let host = ViewHost(controller)
        defer { host.close() }
        let option: UIControl = try find("welcome.option.privacy.analytics", in: controller.view)

        option.sendActions(for: .touchUpInside)
        XCTAssertTrue(option.isSelected)
        XCTAssertTrue(outcomes.isEmpty)
        try tap("welcome.skip", in: controller)
        XCTAssertEqual(outcomes, [.skipped])
        XCTAssertTrue(controller.parent === host.container)

        try tap("welcome.primary", in: controller)
        try tap("welcome.skip", in: controller)
        XCTAssertEqual(controller.currentPageID, "privacy")
        XCTAssertEqual(outcomes, [.skipped])
    }

    @MainActor
    func testSinglePageUsesHostStringsAndLeavesModalDismissalToTheHost() async throws {
        var outcomes: [WelcomeOutcome] = []
        let controller = try WelcomeViewController(
            pages: [informationPage("only")],
            strings: WelcomeStrings(back: "Previous", skip: "Later", continue: "Next", getStarted: "Start Reading")
        ) { outcomes.append($0) }
        let host = ModalHost()
        defer { host.close() }
        await host.present(controller)
        layout(controller)
        XCTAssertTrue(host.presenter.presentedViewController === controller)
        let back: UIButton = try find("welcome.back", in: controller.view)
        let skip: UIButton = try find("welcome.skip", in: controller.view)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        XCTAssertTrue(back.isHidden)
        XCTAssertTrue(skip.isHidden)
        XCTAssertEqual(primary.configuration?.title, "Start Reading")
        XCTAssertEqual(progress.numberOfPages, 1)
        XCTAssertEqual(progress.currentPage, 0)
        XCTAssertTrue(controller.isModalInPresentation)

        primary.sendActions(for: .touchUpInside)

        XCTAssertEqual(outcomes, [.completed(WelcomeAnswers(values: [:]))])
        XCTAssertTrue(host.presenter.presentedViewController === controller)
        XCTAssertFalse(controller.isBeingDismissed)
        XCTAssertFalse(primary.isEnabled)
        await host.dismiss()
    }

    // MARK: - Page Lifecycle & Interrupted Transitions

    @MainActor
    func testMediaActivatesOnlyWhenVisibleAndSettledAndBalancesLifecycleCalls() throws {
        var events: [String] = []
        var createdMedia = 0
        @MainActor func media(_ id: String) -> WelcomeMedia {
            WelcomeMedia(makeView: {
                createdMedia += 1
                return UIView()
            }, preferredHeight: { _, _ in 120 }, didBecomeActive: { _ in
                events.append("active:\(id)")
            }, didResignActive: { _ in
                events.append("inactive:\(id)")
            })
        }
        let controller = try WelcomeViewController(pages: [
            informationPage("first", media: media("first")),
            informationPage("second", media: media("second"))
        ]) { _ in }
        XCTAssertEqual(createdMedia, 0)
        let host = ViewHost(controller)
        defer { host.close() }
        let collection: UICollectionView = try find("welcome.pages", in: controller.view)
        XCTAssertGreaterThan(createdMedia, 0)
        XCTAssertTrue(events.isEmpty)

        appear(controller)
        controller.scrollViewDidEndDecelerating(collection)
        XCTAssertEqual(events, ["active:first"])

        controller.scrollViewWillBeginDragging(collection)
        collection.setContentOffset(CGPoint(x: collection.bounds.width * 0.4, y: 0), animated: false)
        layout(controller)
        XCTAssertEqual(events, ["active:first", "inactive:first"])

        collection.setContentOffset(CGPoint(x: collection.bounds.width, y: 0), animated: false)
        layout(controller)
        controller.scrollViewDidEndDecelerating(collection)
        controller.scrollViewDidEndDecelerating(collection)
        XCTAssertEqual(controller.currentPageID, "second")
        XCTAssertEqual(events, ["active:first", "inactive:first", "active:second"])

        disappear(controller)
        XCTAssertEqual(events, ["active:first", "inactive:first", "active:second", "inactive:second"])
        appear(controller)
        XCTAssertEqual(events.last, "active:second")
        try tap("welcome.primary", in: controller)
        XCTAssertEqual(events, [
            "active:first", "inactive:first", "active:second", "inactive:second",
            "active:second", "inactive:second"
        ])
        disappear(controller)
        appear(controller)
        XCTAssertEqual(events.count, 6)
    }

    @MainActor
    func testInterruptedAnimatedNavigationKeepsItsTargetOnSameSizeReappearance() async throws {
        guard !UIAccessibility.isReduceMotionEnabled else {
            throw XCTSkip("Animated navigation is disabled by the system Reduce Motion setting.")
        }
        let controller = try WelcomeViewController(pages: [
            informationPage("first"), informationPage("second"), informationPage("third")
        ]) { _ in }
        let host = ModalHost()
        defer { host.close() }
        await host.present(controller)
        layout(controller)
        let collection: UICollectionView = try find("welcome.pages", in: controller.view)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        XCTAssertTrue(controller.view.window === host.window)
        let viewportSize = collection.bounds.size

        primary.sendActions(for: .touchUpInside)
        XCTAssertFalse(primary.isEnabled)
        XCTAssertEqual(controller.currentPageID, "first")
        // Dismiss before the animation advances from the starting page. Mutating
        // contentOffset here would cancel the animation through a different path.
        await host.dismiss()

        XCTAssertEqual(controller.currentPageID, "second")
        XCTAssertEqual(collection.contentOffset.x, viewportSize.width, accuracy: 0.5)
        await host.present(controller)
        layout(controller)
        XCTAssertEqual(collection.bounds.size, viewportSize)
        XCTAssertEqual(controller.currentPageID, "second")
        XCTAssertEqual(collection.contentOffset.x, viewportSize.width, accuracy: 0.5)
        XCTAssertEqual(progress.currentPage, 1)
        XCTAssertTrue(primary.isEnabled)
        XCTAssertTrue(collection.isScrollEnabled)
        await host.dismiss()
    }

    @MainActor
    func testInterruptedUserDragSnapsToTheNearestPageBeforeReappearing() throws {
        let controller = try WelcomeViewController(pages: [
            informationPage("first"), informationPage("second")
        ]) { _ in }
        let host = ViewHost(controller)
        defer { host.close() }
        let collection: UICollectionView = try find("welcome.pages", in: controller.view)
        let primary: UIButton = try find("welcome.primary", in: controller.view)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view)
        appear(controller)
        let width = collection.bounds.width

        for (partialOffset, expectedIndex, expectedID) in [(0.65, 1, "second"), (0.35, 0, "first")] {
            controller.scrollViewWillBeginDragging(collection)
            collection.setContentOffset(CGPoint(x: width * CGFloat(partialOffset), y: 0), animated: false)
            layout(controller)
            XCTAssertFalse(primary.isEnabled)

            // There is no drag/deceleration completion callback before disappearance.
            disappear(controller)
            XCTAssertEqual(controller.currentPageID, expectedID)
            XCTAssertEqual(collection.contentOffset.x, width * CGFloat(expectedIndex), accuracy: 0.5)
            appear(controller)
            layout(controller)

            XCTAssertEqual(controller.currentPageID, expectedID)
            XCTAssertEqual(collection.contentOffset.x, width * CGFloat(expectedIndex), accuracy: 0.5)
            XCTAssertEqual(progress.currentPage, expectedIndex)
            XCTAssertTrue(primary.isEnabled)
            XCTAssertTrue(collection.isScrollEnabled)
        }
    }

    // MARK: - Media Sizing & Dynamic Type

    @MainActor
    func testMediaSizingUsesAvailableWidthAndUpdatesWhenTheViewportChanges() throws {
        var measuredWidths: [CGFloat] = []
        let mediaView = UIView()
        let media = WelcomeMedia(makeView: { mediaView }, preferredHeight: { _, width in
            measuredWidths.append(width)
            return width / 2
        })
        let content = WelcomePageContentView(page: informationPage("media", media: media),
                                             appearance: WelcomeAppearance(), selections: [:]) { _, _ in }
        let contentController = UIViewController()
        contentController.view = content
        let host = ViewHost(contentController, size: CGSize(width: 320, height: 240))
        defer { host.close() }
        layout(contentController)
        let firstWidth = try XCTUnwrap(measuredWidths.last)
        XCTAssertEqual(firstWidth, 272, accuracy: 0.5)
        XCTAssertEqual(mediaView.bounds.height, firstWidth / 2, accuracy: 0.5)

        content.frame.size.width = 500
        layout(contentController)

        let nextWidth = try XCTUnwrap(measuredWidths.last)
        XCTAssertEqual(nextWidth, 452, accuracy: 0.5)
        XCTAssertEqual(mediaView.bounds.height, nextWidth / 2, accuracy: 0.5)

        content.frame.size.width = 1024
        layout(contentController)
        XCTAssertEqual(try XCTUnwrap(measuredWidths.last), 560, accuracy: 0.5)
        XCTAssertEqual(mediaView.bounds.height, 280, accuracy: 0.5)
    }

    @MainActor
    func testCustomMediaCanMeasureItsOwnSubviewsWithoutInheritingThePlaceholderHeight() throws {
        let mediaView = UIView()
        let label = UILabel()
        label.text = "Custom media measures its own content."
        label.font = .systemFont(ofSize: 17)
        label.numberOfLines = 0
        label.translatesAutoresizingMaskIntoConstraints = false
        mediaView.addSubview(label)
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: mediaView.leadingAnchor, constant: 16),
            label.trailingAnchor.constraint(equalTo: mediaView.trailingAnchor, constant: -16),
            label.topAnchor.constraint(equalTo: mediaView.topAnchor, constant: 16),
            label.bottomAnchor.constraint(equalTo: mediaView.bottomAnchor, constant: -16)
        ])
        @MainActor func fittingHeight(_ view: UIView, width: CGFloat) -> CGFloat {
            view.systemLayoutSizeFitting(CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
                                         withHorizontalFittingPriority: .required,
                                         verticalFittingPriority: .fittingSizeLevel).height
        }
        let expectedHeight = fittingHeight(mediaView, width: 272)
        XCTAssertGreaterThan(expectedHeight, 32)
        XCTAssertLessThan(expectedHeight, 200)
        var measuredHeights: [CGFloat] = []
        let media = WelcomeMedia(makeView: { mediaView }, preferredHeight: { view, width in
            let height = fittingHeight(view, width: width)
            measuredHeights.append(height)
            return height
        })
        let content = WelcomePageContentView(page: informationPage("fitting-media", media: media),
                                             appearance: WelcomeAppearance(), selections: [:]) { _, _ in }
        let contentController = UIViewController()
        contentController.view = content
        let host = ViewHost(contentController, size: CGSize(width: 320, height: 400))
        defer { host.close() }
        layout(contentController)

        XCTAssertEqual(try XCTUnwrap(measuredHeights.last), expectedHeight, accuracy: 0.5)
        XCTAssertEqual(mediaView.bounds.height, expectedHeight, accuracy: 0.5)
    }

    @MainActor
    func testLargeDynamicTypeContentScrollsInAShortViewportWithoutShrinkingText() throws {
        let page = WelcomePage(id: "large-text", template: .options(WelcomeOptions(
            content: WelcomeContent(title: "Choose how to build your library",
                                    body: "These options can be changed later. Your reading preferences stay under your control."),
            choices: [
                WelcomeOption(id: "sync", title: "Keep my library synchronized",
                              detail: "Make my reading progress available on all of my devices."),
                WelcomeOption(id: "analytics", title: "Share anonymous usage information",
                              detail: "Help improve the app with optional reports.")
            ]
        )))
        let content = WelcomePageContentView(page: page, appearance: WelcomeAppearance(), selections: [:]) { _, _ in }
        let contentController = UIViewController()
        contentController.view = content
        let host = ViewHost(contentController, size: CGSize(width: 320, height: 240))
        defer { host.close() }
        if #available(iOS 17.0, *) {
            contentController.traitOverrides.preferredContentSizeCategory = .accessibilityExtraExtraExtraLarge
            contentController.updateTraitsIfNeeded()
            for view in descendants(content) {
                view.updateTraitsIfNeeded()
            }
        } else {
            host.container.setOverrideTraitCollection(
                UITraitCollection(preferredContentSizeCategory: .accessibilityExtraExtraExtraLarge),
                forChild: contentController
            )
        }
        layout(contentController)

        let scroll: UIScrollView = try find("welcome.content.large-text", in: content)
        let heading: UILabel = try find("welcome.title.large-text", in: content)
        let lastOption: UIControl = try find("welcome.option.large-text.analytics", in: content)
        XCTAssertEqual(content.traitCollection.preferredContentSizeCategory, .accessibilityExtraExtraExtraLarge)
        XCTAssertGreaterThan(scroll.contentSize.height, scroll.bounds.height)
        XCTAssertEqual(scroll.contentSize.width, scroll.bounds.width, accuracy: 0.5)
        XCTAssertGreaterThan(heading.font.pointSize, 34)
        XCTAssertFalse(heading.adjustsFontSizeToFitWidth)
        XCTAssertEqual(heading.numberOfLines, 0)
        XCTAssertGreaterThanOrEqual(lastOption.bounds.height, 64)
        let optionFrame = lastOption.convert(lastOption.bounds, to: scroll)
        XCTAssertLessThanOrEqual(optionFrame.maxY, scroll.contentSize.height + 0.5)
    }

    // MARK: - Page Fixtures

    @MainActor
    private func informationPage(_ id: String, media: WelcomeMedia? = nil) -> WelcomePage {
        WelcomePage(id: id, template: .information(WelcomeContent(title: id, media: media)))
    }

    @MainActor
    private func optionsPage(_ id: String, choices: [WelcomeOption]) -> WelcomePage {
        WelcomePage(id: id, template: .options(WelcomeOptions(content: WelcomeContent(title: id), choices: choices)))
    }

    // MARK: - View Interaction Helpers

    @MainActor
    private func find<T: UIView>(_ identifier: String, in root: UIView,
                                file: StaticString = #filePath, line: UInt = #line) throws -> T {
        try XCTUnwrap(descendants(root).first { $0.accessibilityIdentifier == identifier } as? T,
                      "Missing \(identifier)", file: file, line: line)
    }

    @MainActor
    private func descendants(_ root: UIView) -> [UIView] {
        [root] + root.subviews.flatMap { descendants($0) }
    }

    @MainActor
    private func tap(_ identifier: String, in controller: WelcomeViewController,
                     file: StaticString = #filePath, line: UInt = #line) throws {
        let control: UIControl = try find(identifier, in: controller.view, file: file, line: line)
        control.sendActions(for: .touchUpInside)
        layout(controller)
    }

    @MainActor
    private func appear(_ controller: UIViewController) {
        controller.beginAppearanceTransition(true, animated: false)
        controller.endAppearanceTransition()
    }

    @MainActor
    private func disappear(_ controller: UIViewController) {
        controller.beginAppearanceTransition(false, animated: false)
        controller.endAppearanceTransition()
    }

    @MainActor
    private func layout(_ controller: UIViewController) {
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        for collection in descendants(controller.view).compactMap({ $0 as? UICollectionView }) {
            collection.layoutIfNeeded()
        }
        // Width-dependent media heights are updated during the first layout pass.
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
    }
}

// MARK: - Visible Modal Test Host

/// A real, visible UIKit presentation keeps collection-view animations asynchronous
/// and provides complete appearance transitions without timers or run-loop sleeps.
@MainActor
private final class ModalHost {

    let window = UIWindow(frame: UIScreen.main.bounds)
    let presenter = ModalHostViewController()

    init() {
        window.rootViewController = presenter
    }

    func present(_ controller: UIViewController) async {
        if window.isHidden {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                presenter.onNextAppearance = { continuation.resume() }
                window.makeKeyAndVisible()
            }
        }
        controller.modalPresentationStyle = .fullScreen
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            presenter.present(controller, animated: false) { continuation.resume() }
        }
    }

    func dismiss() async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            presenter.dismiss(animated: false) { continuation.resume() }
        }
    }

    func close() {
        window.isHidden = true
        window.rootViewController = nil
    }
}

@MainActor
private final class ModalHostViewController: UIViewController {

    /// Resumes the waiting test only after UIKit finishes the presenter's appearance transition.
    var onNextAppearance: (() -> Void)?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        let callback = onNextAppearance
        onNextAppearance = nil
        callback?()
    }
}

// MARK: - Containment Test Host

/// Lays out a child controller in a hidden window so tests can drive appearance and scrolling explicitly.
@MainActor
private final class ViewHost {

    let window: UIWindow
    let container = UIViewController()
    let controller: UIViewController

    init(_ controller: UIViewController, size: CGSize = CGSize(width: 390, height: 844)) {
        self.controller = controller
        window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.rootViewController = container

        // Complete containment without showing the window or starting automatic appearance transitions.
        container.loadViewIfNeeded()
        container.view.frame = window.bounds
        container.addChild(controller)
        controller.loadViewIfNeeded()
        container.view.addSubview(controller.view)
        controller.view.frame = container.view.bounds
        controller.didMove(toParent: container)

        // Resolve the container first, then the page's width-dependent media layout.
        container.view.setNeedsLayout()
        container.view.layoutIfNeeded()
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
    }

    func close() {
        controller.willMove(toParent: nil)
        controller.view.removeFromSuperview()
        controller.removeFromParent()
        window.rootViewController = nil
    }
}
