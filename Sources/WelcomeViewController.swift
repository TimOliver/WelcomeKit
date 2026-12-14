//
//  WelcomeViewController.swift
//
//  Copyright 2026 Timothy Oliver. All rights reserved.
//
//  Permission is hereby granted, free of charge, to any person obtaining a copy
//  of this software and associated documentation files (the "Software"), to
//  deal in the Software without restriction, including without limitation the
//  rights to use, copy, modify, merge, publish, distribute, sublicense, and/or
//  sell copies of the Software, and to permit persons to whom the Software is
//  furnished to do so, subject to the following conditions:
//
//  The above copyright notice and this permission notice shall be included in
//  all copies or substantial portions of the Software.
//
//  THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS
//  OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
//  FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
//  AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY,
//  WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR
//  IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.

import UIKit

/// Receives the outcome of a welcome flow. The host handles dismissal and persistence.
@MainActor
public protocol WelcomeViewControllerDelegate: AnyObject {

    /// Called once when the user completes or skips the flow.
    /// - Parameters:
    ///   - controller: The controller whose flow has finished.
    ///   - outcome: The user's answers when completed, or `.skipped`.
    func welcomeViewController(_ controller: WelcomeViewController, didFinishWith outcome: WelcomeOutcome)
}

/// Presents configured pages and returns a single outcome. The host owns dismissal
/// and persistence. Create a new controller for each new onboarding flow.
/// The flow always supplies its own presentation, which floats at regular widths and covers compact windows.
@MainActor
public final class WelcomeViewController: UIViewController {

    // MARK: - Public Properties

    /// The stable identifier of the current page. Updated when a page transition settles.
    public var currentPageID: WelcomePage.ID {
        state.pages[state.index].id
    }

    /// Notified once when the user completes or skips the flow. The host handles dismissal.
    public weak var delegate: WelcomeViewControllerDelegate?

    // MARK: - Private Properties

    /// The page definitions, current position, and pending answers for this flow.
    private let state: WelcomeFlowState

    /// The colors, base fonts, and content width supplied by the host.
    private let appearance: WelcomeAppearance

    /// The host's localized navigation and completion button titles.
    private let strings: WelcomeStrings

    /// Cleared when the first page starts so returning to the flow never repeats its delay.
    private var pendingEntrance: WelcomeEntrance?

    /// One content view per page for the life of the flow, so media is created once and option
    /// rows keep their own state.
    /// The first page is prepared for the entrance so it never appears before it animates in.
    private lazy var pagingView = WelcomePagingView(pages: state.pages.enumerated().map { index, page in
        // Create the page, giving only the first one the entrance, and record option changes as they happen.
        let content = WelcomePageContentView(
            page: page,
            appearance: appearance,
            entrance: index == 0 ? pendingEntrance : nil
        ) { [weak self] optionID, selected in
            self?.state.setSelection(selected, optionID: optionID)
        }

        // Re-evaluate the footer's background whenever the page's content scrolls beneath it.
        content.onContentPositionChange = { [weak self] in
            self?.updateFooterBackground()
        }
        return content
    })

    /// Owns the fixed controls above the pages, passing touches through its empty space.
    private lazy var controlsView = WelcomeControlsView(numberOfPages: state.pages.count,
                                                        appearance: appearance, strings: strings,
                                                        animatesEntrance: pendingEntrance != nil)

    /// The settled page whose content lifecycle is active.
    private weak var activeContent: WelcomePageContentView?

    /// Whether UIKit has finished presenting the controller.
    private var isVisible = false

    /// The one countdown shared by the presentation and the settled page.
    private var appearanceTask: Task<Void, Never>?

    /// The page movement currently in progress, including its destination once known.
    private var pageTransition: WelcomePageTransition = .idle

    /// The page the dots and the primary title describe: where a released swipe, Continue, or Back
    /// is heading, otherwise whichever page is mostly in view.
    private var displayedPage: Int {
        pageTransition.destination ?? pagingView.nearestPage
    }

    /// The last page size, used to detect rotation and changes to the available window size.
    private var previousViewportSize: CGSize = .zero

    // MARK: - View Creation

    /// Creates a new onboarding flow with independent navigation and pending answers.
    /// - Parameters:
    ///   - pages: The pages to display, in order. Page IDs and option IDs must each be nonempty
    ///     and unique across the flow. An invalid configuration
    ///     is a programmer error and stops execution with a description of the problem.
    ///   - appearance: The colors, base fonts, and content width. Uses the default appearance when `nil`.
    ///   - strings: The navigation button titles. Defaults to WelcomeKit's bundled localized copy.
    ///   - entrance: The first page's one-time animation, or `nil` for none. By default it
    ///     starts with the presentation. Reduce Motion uses a short fade.
    ///
    /// Set `delegate` to receive the outcome. The host is responsible for dismissal,
    /// persistence, and any work requested by the answers.
    public init(pages: [WelcomePage],
                appearance: WelcomeAppearance? = nil,
                strings: WelcomeStrings = WelcomeStrings(),
                entrance: WelcomeEntrance? = .standard) {

        // Validate page identity and capture each option's initial value before creating the UI.
        state = WelcomeFlowState(pages: pages)

        // Keep these settings until UIKit requests the view hierarchy.
        self.appearance = appearance ?? WelcomeAppearance()
        self.strings = strings
        pendingEntrance = entrance

        super.init(nibName: nil, bundle: nil)

        // Exiting a modal interactively would otherwise bypass the outcome contract.
        isModalInPresentation = true

        // Present as a centered sheet where there's room to show the app behind it, and full screen
        // where the width is compact. The flow supplies the sheet itself, since the system's form
        // sheet is attached to the bottom edge on some devices. UIKit holds the delegate weakly.
        transitioningDelegate = sheetTransitioning
    }

    /// Always `.custom`: the flow floats as a sheet where the width is regular and covers the
    /// screen where it's compact, moving between the two as the window changes. Other styles are ignored.
    public override var modalPresentationStyle: UIModalPresentationStyle {
        get { .custom }
        set {}
    }

    // MARK: - Sheet Sizing

    /// Whether the host set a preferred content size of its own, which then takes precedence
    /// over the size measured from the pages.
    private var hasHostPreferredContentSize = false

    /// The flow's size when presented as a sheet. The flow measures this from its pages, so
    /// set it before presenting only to override that.
    public override var preferredContentSize: CGSize {
        get { super.preferredContentSize }
        set {
            super.preferredContentSize = newValue
            hasHostPreferredContentSize = true
        }
    }

    /// The window space available to a floating sheet, absent when covering the display.
    private var sheetSpace: WelcomeSheetLayout.Space? {
        (presentationController as? WelcomeSheetPresentationController)?.sheetSpace
    }

    /// The sheet's sizing policy for the window it currently floats in. A host's preferred size
    /// takes precedence over this policy.
    private var sheetLayout: WelcomeSheetLayout {
        WelcomeSheetLayout(space: sheetSpace,
                           hasHostPreferredContentSize: hasHostPreferredContentSize,
                           contentSizeCategory: traitCollection.preferredContentSizeCategory,
                           isCompact: traitCollection.verticalSizeClass == .compact,
                           safeAreaInsets: view.safeAreaInsets, isRightToLeft: isRightToLeft)
    }

    /// The layout that produced the last preferred size. A control title or font change
    /// invalidates it independently of the window geometry.
    private var measuredLayout: WelcomeSheetLayout?

    /// Measures the tallest page only when its inputs change. UIKit may request layout on
    /// every swipe and again when we assign a new preferred size.
    private func updateSheetSize(for layout: WelcomeSheetLayout) {
        guard !layout.hasHostPreferredContentSize, layout != measuredLayout else { return }
        measuredLayout = layout

        // Bypass our setter so only an explicit host assignment opts out of automatic sizing.
        let size = layout.measuredSize(pages: pagingView.pages, controls: controlsView,
                                       maximumContentWidth: appearance.maximumContentWidth)
        if super.preferredContentSize != size {
            super.preferredContentSize = size
        }
    }

    // MARK: - Presentation

    /// Draws the rounded fill without clipping the blur on the controller's transparent root.
    internal let presentationBackgroundView = UIView()

    /// The fill, scroll viewport, and bar material reach the outer edge. The pager already
    /// confines scrolling to its viewport, so the three views need no enclosing mask.
    internal var roundedSurfaces: [UIView] {
        [presentationBackgroundView, pagingView, controlsView.backgroundView]
    }

    /// Full-screen corners follow the window during a zoom. At rest the window alone
    /// masks the edges so a second rounded edge can't expose a sliver of the backdrop.
    internal var isZooming = false {
        didSet {
            if sheetSpace == nil { updateCorners(sheetRadius: nil) }
        }
    }

    /// Use the slower dismissal only when the user actually tapped Get Started.
    internal var didComplete: Bool {
        if case .completed? = state.outcome { return true }
        return false
    }

    /// Supplies the centered sheet the flow presents itself in by default.
    private let sheetTransitioning = WelcomeSheetTransitioningDelegate()

    /// The flow requires validated pages before UIKit loads its view.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(pages:appearance:strings:entrance:).")
    }

    // MARK: - View Lifecycle

    /// Builds the page container and the fixed navigation controls.
    public override func viewDidLoad() {
        super.viewDidLoad()

        // Apply the host's appearance before configuring child views.
        view.backgroundColor = .clear
        view.isOpaque = false
        presentationBackgroundView.backgroundColor = appearance.backgroundColor
        presentationBackgroundView.isUserInteractionEnabled = false
        if let tintColor = appearance.tintColor {
            view.tintColor = tintColor
        }

        // Blur the siblings together. A mask on their parent would cut the blur off at the edge.
        view.addSubview(presentationBackgroundView)
        for surface in roundedSurfaces { surface.layer.cornerCurve = .continuous }

        // The controls sit above the pager and pass touches through their empty space.
        configurePagingView()
        configureControls()
        updateControls()

        // Provide a preferred size even before the presentation has a window.
        updateSheetSize(for: sheetLayout)
    }

    /// Start counting once the animated presentation has put the view in its window.
    public override func viewIsAppearing(_ animated: Bool) {
        super.viewIsAppearing(animated)
        guard animated, isBeingPresented, transitionCoordinator?.isInteractive != true,
              let entrance = pendingEntrance, !UIAccessibility.isVoiceOverRunning else { return }
        scheduleEntrance(after: entrance.delay)
    }

    /// Restores the current page and activates its media once the controller is visible.
    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        isVisible = true

        // A long delay keeps running across viewDidAppear. A shorter one has already
        // revealed the artwork and cleared pendingEntrance, so only playback remains.
        guard appearanceTask == nil else { return }

        // The sheet and its backdrop belong in the first frame. Only the entrance waits.
        let sceneState = view.window?.windowScene?.activationState ?? .foregroundActive
        let delay = pendingEntrance?.delay ?? 0
        let needsDelay = delay > 0 && !UIAccessibility.isVoiceOverRunning
        if needsDelay || sceneState != .foregroundActive {
            scheduleEntrance(after: delay)
        } else {
            showCurrentPage()
        }
    }

    /// Wait for an active scene before counting down the first page's delay.
    private func scheduleEntrance(after delay: TimeInterval) {
        // Keep a swipe from revealing the next page while the first is still hidden.
        pagingView.isUserInteractionEnabled = false
        let scene = view.window?.windowScene
        appearanceTask = Task { [weak self] in
            await WelcomeEntrance.waitForAppearance(in: scene, delay: delay)
            guard !Task.isCancelled else { return }
            self?.showCurrentPage()
        }
    }

    /// Reveal the artwork when the delay expires. Playback waits for both the delay and UIKit.
    private func showCurrentPage() {
        appearanceTask = nil
        pendingEntrance = nil

        // Once the page starts appearing, it can take touches even while the sheet is zooming.
        pagingView.isUserInteractionEnabled = !state.isFinished
        guard isVisible else {
            controlsView.reveal(endingWith: pagingView.pages[0].startEntrance())
            return
        }

        // The user may already be dragging or following a button tap when viewDidAppear runs.
        // Let that movement settle on its own destination before activating the media.
        guard pageTransition == .idle else { return }
        view.layoutIfNeeded()
        pagingView.scroll(toPage: state.index)
        settleOnVisiblePage(announce: false)
    }

    /// Stops media and resolves an interrupted transition so the next appearance starts on a settled page.
    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        // Stop the active page's media while the flow is off screen.
        appearanceTask?.cancel()
        appearanceTask = nil
        isVisible = false
        updateFooterBackground()
        stopContent()

        // Resolve an interrupted transition before the next appearance. A swipe snaps to the nearest page.
        resolveTransition(otherwiseSettlingOn: pagingView.nearestPage)
    }

    // MARK: - View Sizing & Layout

    /// Positions the controls and resizes each page while preserving the current or requested page's identity.
    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        // A launch or surrounding animation must never grow the background from zero.
        // After appearance, keep participating in UIKit's rotation and resize animations.
        if !isVisible || previousViewportSize == .zero {
            UIView.performWithoutAnimation { layoutFlow() }
        } else {
            layoutFlow()
        }
    }

    /// Lays out the shared surface, preserving the intended destination across a resize.
    private func layoutFlow() {
        presentationBackgroundView.frame = view.bounds

        // Lay out the controls and pages, then fit the sheet to them. The sheet's container is known by
        // now, including resizes that keep the same size class, and trait changes have reached every page.
        let sheetLayout = self.sheetLayout
        // Mirroring swaps physical page positions even when the viewport size stays the same.
        let directionChanged = pagingView.isRightToLeft != sheetLayout.isRightToLeft
        layoutControls(for: sheetLayout)
        updateSheetSize(for: sheetLayout)

        // Ordinary layout passes must leave an in-progress swipe alone.
        let size = pagingView.bounds.size
        guard size.width > 0, size.height > 0, directionChanged || size != previousViewportSize else { return }
        previousViewportSize = size

        // Preserve identity across mirroring, rotation and split-view resizing, including an
        // interrupted animated transition. Do not derive the new index from an old offset.
        // The pages were just laid out at the new width. Moving the offset in the same pass lets it
        // animate alongside them, so the current page stays aligned with the screen throughout.
        stopContent()
        resolveTransition(otherwiseSettlingOn: state.index)
        activateCurrentContent()
    }

    /// Commits a page for an interrupted transition and scrolls to it, without activating it.
    /// The transition's own Continue or Back destination takes precedence over `index`.
    private func resolveTransition(otherwiseSettlingOn index: Int) {
        // A Continue or Back destination takes precedence over the suggested page.
        let index = pageTransition.programmaticDestination ?? index

        // Stop an interrupted Continue or Back spring, but otherwise leave the scroll view's
        // animations alone: rotation lays out inside its own animation, and removing that would
        // snap the scroll view to its new size while the pages still slide into their new places.
        if pageTransition.programmaticDestination != nil {
            pagingView.layer.removeAllAnimations()
        }

        // Commit the page, jump straight to it, and end the transition.
        state.move(to: index)
        pagingView.scroll(toPage: state.index)
        stopTransition()
    }

    /// Reflows the pages and controls when the available space or text size changes.
    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        // Rotating a phone changes its vertical size class, which moves the controls and rearranges
        // the pages. The layout runs inside the rotation's animation, so they move into place.
        view.setNeedsLayout()
    }

    /// Use the sheet's button geometry when floating and the display's corners during a full-screen zoom.
    private func updateCorners(sheetRadius: CGFloat?) {
        if #available(iOS 26.0, *) {
            let radius: UICornerRadius = sheetRadius == nil && isZooming
                ? .containerConcentric() : .fixed(Double(sheetRadius ?? 0))
            let corners = UICornerConfiguration.corners(radius: radius)
            for surface in [presentationBackgroundView, pagingView] where surface.cornerConfiguration != corners {
                surface.cornerConfiguration = corners
            }

            controlsView.updateBackgroundCorners(radius: radius)
        } else {
            for surface in roundedSurfaces { surface.layer.cornerRadius = sheetRadius ?? 0 }
        }
    }

    /// Applies the measured controls and keeps each page clear of the visible navigation buttons.
    private func layoutControls(for sheetLayout: WelcomeSheetLayout) {
        // The overlay shares the page viewport, with the root view supplying its safe area and occlusions.
        controlsView.frame = view.bounds
        // A roomy sheet sets its controls further in and apart, and its corners follow to stay
        // concentric with Back and Skip.
        let environment = WelcomeControlsLayout.Environment(view: view, traits: traitCollection,
                                                            isSheet: sheetLayout.space != nil,
                                                            sheetSpacing: sheetLayout.controlSpacing)
        let layout = controlsView.applyLayout(in: environment)
        let radius = WelcomeControlsLayout.sheetCornerRadius(buttonHeight: layout.controls.back.height,
                                                             inset: environment.sheetSpacing.cornerInset)
        updateCorners(sheetRadius: environment.isSheet ? radius : nil)

        pagingView.layoutPages(in: view.bounds, sheet: sheetLayout, controls: layout)

        // The new insets may change whether content flows beneath the footer.
        updateFooterBackground()
    }

    // MARK: - View Configuration

    /// Adds the pager beneath the controls added after it, and connects its paging events.
    private func configurePagingView() {
        pagingView.accessibilityIdentifier = "welcome.pages"
        pagingView.isRightToLeft = isRightToLeft
        view.addSubview(pagingView)

        // Route each paging event to the flow, which decides what it means for the current transition.
        pagingView.onSwipeBegan = { [weak self] in self?.swipeDidBegin() }
        pagingView.onScroll = { [weak self] in self?.pagesDidScroll() }
        pagingView.onSwipeTargetChanged = { [weak self] index in self?.swipeWillLand(on: index) }
        pagingView.onSettle = { [weak self] in self?.pagesDidSettle() }
    }

    /// Adds the fixed overlay above the pages and routes its actions back to the flow.
    private func configureControls() {
        controlsView.onBack = { [weak self] in self?.goBack() }
        controlsView.onSkip = { [weak self] in self?.skip() }
        controlsView.onAdvance = { [weak self] in self?.advance() }
        controlsView.onSizeChange = { [weak self] in
            // A new title or font changes the space the controls leave the pages, so measure again.
            self?.measuredLayout = nil
            self?.view.setNeedsLayout()
        }
        view.addSubview(controlsView)
    }

    /// Refreshes the controls from the flow state and the visible scroll position.
    private func updateControls() {
        updateControlState()

        // Every page is in the scroll view, so keep VoiceOver on the current one rather than
        // letting it wander onto pages off screen.
        for (index, content) in pagingView.pages.enumerated() {
            content.accessibilityElementsHidden = index != state.index
        }

        // Lay out again, since a new primary title may need a different height.
        view.setNeedsLayout()
    }

    /// Supplies the overlay with presentation state, keeping navigation decisions in the controller.
    private func updateControlState() {
        controlsView.update(pagePosition: pagingView.position, displayedPage: displayedPage,
                            isAnimatingPageChange: pageTransition.programmaticDestination != nil,
                            isEnabled: !state.isFinished)
    }

    // MARK: - Navigation Actions

    /// Whether pages and controls run from right to left.
    private var isRightToLeft: Bool {
        view.effectiveUserInterfaceLayoutDirection == .rightToLeft
    }

    /// Advances one page, or returns the final answers when Get Started is tapped.
    private func advance() {
        // Get Started appears before the final page settles. Wait for it to land
        // so a second quick tap cannot skip that page's options.
        if pageTransition == .idle, state.isLastPage {
            finish(state.complete())
        } else {
            navigate(to: (pageTransition.programmaticDestination ?? state.index) + 1)
        }
    }

    /// Returns to the previous page, or to the one before a transition's destination while
    /// Continue or Back is still moving.
    private func goBack() {
        navigate(to: (pageTransition.programmaticDestination ?? state.index) - 1)
    }

    /// Ends an unfinished flow without returning its pending answers.
    /// Skipping may interrupt a swipe before the final page settles.
    private func skip() {
        // Back can reveal Skip before the previous page becomes the settled page.
        let leavingLastPage = pageTransition != .idle && pagingView.position < CGFloat(state.index)
        finish(state.skip(leavingLastPage: leavingLastPage))
    }

    // MARK: - Page Transitions

    /// Starts a button-driven transition and activates the destination only after scrolling settles.
    private func navigate(to index: Int) {
        guard !state.isFinished, state.pages.indices.contains(index) else { return }

        // Continue or Back can redirect a transition already in motion, but a swipe in progress
        // belongs to the user's finger.
        if case .swiping = pageTransition { return }

        // Suspend media and swipes until the button transition has finished.
        deactivateMedia()
        pageTransition = .programmatic(destination: index)
        pagingView.isScrollEnabled = false
        updateControls()

        // Off-screen and Reduce Motion transitions settle synchronously. A redirected
        // spring leaves completion to its replacement.
        let animated = (isVisible || isBeingPresented) && !UIAccessibility.isReduceMotionEnabled
        pagingView.move(toPage: index, animated: animated) { [weak self] in
            guard let self, self.pageTransition.programmaticDestination == index else { return }
            self.settleOnVisiblePage(announce: true)
        }
    }

    /// Clears a transition's destination and restores navigation if the flow is still unfinished.
    private func stopTransition() {
        pagingView.cancelPendingReveal()
        pageTransition = .idle
        pagingView.isScrollEnabled = !state.isFinished
        updateControls()
    }

    /// Commits the settled page, restores its answers, and moves VoiceOver focus to its heading
    /// when announcing a user-initiated transition.
    private func settleOnVisiblePage(announce: Bool) {
        guard !state.isFinished else { return }

        // Button navigation has an explicit destination; swipes resolve to the nearest page.
        let index = pageTransition.programmaticDestination ?? pagingView.nearestPage
        state.move(to: index)
        stopTransition()
        activateCurrentContent()

        // Move VoiceOver to the new page's heading after a user-initiated transition.
        if announce, isVisible {
            UIAccessibility.post(notification: .screenChanged, argument: activeContent?.headingAccessibilityElement)
        }
    }

    // MARK: - Page Content Lifecycle

    /// Activates only the settled, visible page. The first page plays its entrance the first time.
    private func activateCurrentContent() {
        guard isVisible, appearanceTask == nil, pageTransition == .idle, !state.isFinished,
              pagingView.bounds.width > 0 else { return }

        // Only one page may be active at a time.
        let content = pagingView.pages[state.index]
        if activeContent !== content {
            activeContent?.deactivate()
            activeContent = content
        }
        guard !content.isActive else { return }

        // Start the page's media, with the first page's entrance once, and fade the footer in as it ends.
        let entranceDuration = content.activate()
        controlsView.reveal(endingWith: entranceDuration)
    }

    /// Pause playback during navigation while the page and controls keep animating.
    private func deactivateMedia() {
        activeContent?.deactivate()
        activeContent = nil
    }

    /// Settle the flow on resize, dismissal, or completion, even during a swipe with no active page.
    private func stopContent() {
        deactivateMedia()
        // Initial layout must leave a prepared entrance hidden until its delay expires.
        guard pendingEntrance == nil else { return }
        pagingView.pages[0].finishEntrance()
        controlsView.finishEntrance()
    }

    /// Shows the control bar's background only while the page in view has content flowing beneath
    /// it, switching mid-swipe as the next page becomes the one mostly on screen.
    private func updateFooterBackground() {
        // The overlay waits for its entrance before revealing the background over obscured content.
        let depth = pagingView.pages[pagingView.nearestPage].contentDepthBeneathControls
        controlsView.setShowsBackground(depth > 8, animated: isVisible)
    }

    // MARK: - Flow Completion

    /// Freezes interaction before handing a terminal outcome to the host. Ignores a `nil` outcome,
    /// which the state object returns when it doesn't accept the action.
    private func finish(_ outcome: WelcomeOutcome?) {
        guard let outcome else { return }

        // Stop the page's media and any transition still in progress.
        stopContent()
        stopTransition()

        // Freeze pending content even if the host keeps this controller visible.
        pagingView.isUserInteractionEnabled = false
        delegate?.welcomeViewController(self, didFinishWith: outcome)
    }
}

// MARK: - Paging Events

private extension WelcomeViewController {

    /// Suspends media and button navigation while the user is paging horizontally.
    func swipeDidBegin() {
        guard !state.isFinished else { return }

        // A partial swipe can spring back to the same entrance.
        deactivateMedia()

        // A new drag may catch a decelerating swipe; its old destination no longer applies.
        pageTransition = .swiping(destination: nil)
        updateControls()
    }

    /// Fades Back and Skip, and moves the dots and title, with the scroll position, so they follow a
    /// swipe or animated transition live. The flow's current page still changes only on settling.
    func pagesDidScroll() {
        guard !state.isFinished else { return }

        // Fade Back and Skip, and blend the footer's background, with the scroll position.
        updateControlState()
        updateFooterBackground()

        // Start each arriving page's media entrance as it comes into view.
        revealArrivingMedia()
    }

    /// Notes where a swipe will land as soon as the user lets go, so the primary button's title
    /// changes while the page decelerates into place.
    func swipeWillLand(on index: Int) {
        guard case .swiping = pageTransition, !state.isFinished else { return }
        pageTransition = .swiping(destination: index)
        updateControls()
        revealArrivingMedia()
    }

    /// During a drag the nearest page can appear. After release only the landing page can.
    func revealArrivingMedia() {
        guard case .swiping(let destination) = pageTransition else { return }
        pagingView.revealMedia(landingOn: destination)
    }

    /// Settles a swipe, or a scrolling animation UIKit ran itself, once the pages come to rest.
    /// Continue and Back settle when their own animation completes.
    func pagesDidSettle() {
        guard pageTransition.programmaticDestination == nil else { return }
        settleOnVisiblePage(announce: true)
    }
}
