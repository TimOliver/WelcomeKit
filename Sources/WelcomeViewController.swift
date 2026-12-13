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
    private lazy var contentViews = state.pages.enumerated().map { index, page in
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
    }

    /// Pages horizontally between every page's content view, and owns their geometry.
    private lazy var pagingView = WelcomePagingView(pages: contentViews)

    /// Owns the fixed controls above the pages, passing touches through its empty space.
    private lazy var controlsView = WelcomeControlsView(numberOfPages: state.pages.count,
                                                        appearance: appearance, strings: strings,
                                                        animatesEntrance: pendingEntrance != nil)

    /// The settled page whose content lifecycle is active.
    private weak var activeContent: WelcomePageContentView?

    /// Whether the controller is on screen and may activate page media.
    private var isVisible = false

    /// Waits for scene activation and any pause requested by the host.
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
    ///   - entrance: The animation the first page plays the first time it settles, or `nil` for
    ///     none. Defaults to `.standard`. Reduce Motion replaces it with a short fade.
    ///
    /// Set `delegate` to receive the outcome. The host is responsible for dismissal,
    /// persistence, and any work requested by the answers.
    public init(pages: [WelcomePage],
                appearance: WelcomeAppearance? = nil,
                strings: WelcomeStrings = WelcomeStrings(),
                entrance: WelcomeEntrance? = .standard) {

        // Validate page identity and capture each option's initial value before creating the UI.
        state = WelcomeFlowState(pages: pages)

        // Set up the UI state
        self.appearance = appearance ?? WelcomeAppearance()
        self.strings = strings
        pendingEntrance = entrance

        // Default override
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

    /// The sheet's sizing policy for the window it currently floats in. A host's preferred size
    /// takes precedence over this policy.
    private var sheetLayout: WelcomeSheetLayout {
        let presentation = presentationController as? WelcomeSheetPresentationController
        return WelcomeSheetLayout(space: presentation?.sheetSpace,
                                  hasHostPreferredContentSize: hasHostPreferredContentSize,
                                  usesAccessibilityText: traitCollection.preferredContentSizeCategory.isAccessibilityCategory)
    }

    /// Everything the measured sheet size depends on besides the pages' own content, which stays
    /// fixed for the life of the flow. The controls report title and font changes separately.
    private struct SheetMeasurementInputs: Equatable {
        let sheetLayout: WelcomeSheetLayout
        let verticalSizeClass: UIUserInterfaceSizeClass
        let contentSizeCategory: UIContentSizeCategory
        let safeAreaInsets: UIEdgeInsets
        let isRightToLeft: Bool
    }

    /// The inputs the current preferred size was measured with, or `nil` when it needs measuring
    /// again. Measuring every page is expensive, and layout runs often, such as during swipes.
    private var sheetMeasurementInputs: SheetMeasurementInputs?

    /// Sizes the sheet to the flow unless the host chose a size: as wide as the content and its
    /// margins, and tall enough for the tallest page between the controls. Smaller portrait
    /// windows cap that height to leave the app visible around the sheet; taller pages scroll.
    /// Runs on every layout pass, by which time trait changes have reached every page's text,
    /// but measures again only when something the size depends on has changed.
    private func updateSheetSize(for sheetLayout: WelcomeSheetLayout) {
        guard !hasHostPreferredContentSize else { return }

        // Skip measuring when nothing the size depends on has changed since the last time.
        let inputs = SheetMeasurementInputs(
            sheetLayout: sheetLayout, verticalSizeClass: traitCollection.verticalSizeClass,
            contentSizeCategory: traitCollection.preferredContentSizeCategory,
            safeAreaInsets: view.safeAreaInsets, isRightToLeft: isRightToLeft
        )
        guard inputs != sheetMeasurementInputs else { return }
        sheetMeasurementInputs = inputs

        // Assign only a changed size, since every assignment asks the presentation to lay out again.
        let size = measuredSheetSize(sheetLayout: inputs.sheetLayout)
        if super.preferredContentSize != size {
            super.preferredContentSize = size
        }
    }

    /// Measures the sheet from the tallest page and the controls the sheet layout keeps around it,
    /// at the actual width the screen can offer. Wide sheets fit their side-by-side pages; small
    /// portrait sheets cap their height and let pages scroll.
    private func measuredSheetSize(sheetLayout: WelcomeSheetLayout) -> CGSize {
        // Find the sheet's width from the content width and its margins, within the space available.
        // The pages lay out with these same margins once the sheet takes this size.
        let margins = sheetLayout.pageMargins
        let maximumContentWidth = max(1, appearance.maximumContentWidth)
        let width = sheetLayout.width(forContentWidth: maximumContentWidth, horizontalMargin: margins.horizontal)

        // Measure at the width the presentation will actually grant, so narrowing the sheet
        // accounts for wrapped text. Each page arranges itself exactly as it will lay out.
        let availableContentWidth = max(0, width - margins.horizontal * 2)
        let arrangement = pageArrangement(for: sheetLayout)
        let tallestPage = contentViews.map {
            $0.fittingHeight(forAvailableWidth: availableContentWidth, arrangement: arrangement)
        }.max() ?? 0

        // Lay the controls out in a sheet of this width, in the same compact bar or rows as on screen,
        // to find the space they leave the pages. Their clearances don't depend on the sheet's height.
        let environment = WelcomeControlsLayout.Environment(
            bounds: CGRect(origin: .zero, size: CGSize(width: width, height: WelcomeSheetLayout.defaultSize.height)),
            safeAreaInsets: view.safeAreaInsets, isCompact: traitCollection.verticalSizeClass == .compact,
            isSheet: true, sheetSpacing: sheetLayout.controlSpacing, isRightToLeft: isRightToLeft
        )
        let insets = controlsView.measure(in: environment).contentInsets

        // Fit the tallest page and its padding between the controls, within the sheet's size limits.
        let height = ceil(insets.top + margins.vertical * 2 + tallestPage + insets.bottom)
        return sheetLayout.size(width: width, fittingHeight: height)
    }

    // MARK: - Presentation

    /// The shared background behind every page and control. It stays at screen size during a
    /// full-screen transition, and follows the rounded surface when the flow floats as a sheet.
    internal let presentationBackgroundView: UIView = {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        view.layer.cornerCurve = .continuous
        return view
    }()

    /// Holds the pages and controls separately from the shared background. Full-screen
    /// transitions scale this content while the background continues to cover the screen.
    /// Normally its layers composite individually; dismissal temporarily flattens them for a clean fade.
    internal let presentationContentView: UIView = {
        let view = UIView()
        view.layer.allowsGroupOpacity = false
        return view
    }()

    /// Completion is only possible on the final page, where Skip is unavailable.
    internal var didComplete: Bool { state.isFinished && state.isLastPage }

    /// Supplies the centered sheet the flow presents itself in by default.
    private let sheetTransitioning = WelcomeSheetTransitioningDelegate()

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
        if let tintColor = appearance.tintColor {
            view.tintColor = tintColor
        }

        // Layer the shared background beneath the container for the pages and controls.
        view.addSubview(presentationBackgroundView)
        view.addSubview(presentationContentView)

        // Configure and scale all of the views
        configurePagingView()
        configureControls()
        updateControls()
        updateSheetSize(for: sheetLayout)
    }

    /// Restores the current page and activates its media once the controller is visible.
    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        // The sheet and its backdrop belong in the first frame. Only the entrance waits.
        let scene = view.window?.windowScene
        let delay = pendingEntrance?.delay ?? 0
        let needsDelay = delay > 0 && !UIAccessibility.isVoiceOverRunning
        if !needsDelay, scene == nil || scene?.activationState == .foregroundActive {
            showCurrentPage()
            return
        }

        // Keep a swipe from revealing the next page while the first is still hidden.
        pagingView.isUserInteractionEnabled = false
        appearanceTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                if let scene, scene.activationState != .foregroundActive {
                    let activations = NotificationCenter.default.notifications(
                        named: UIScene.didActivateNotification, object: scene
                    )
                    for await _ in activations { break }
                    continue
                }

                if needsDelay, !UIAccessibility.isVoiceOverRunning,
                   let nanoseconds = UInt64(exactly: (delay * 1_000_000_000).rounded()) {
                    try? await Task.sleep(nanoseconds: nanoseconds)
                }
                guard !Task.isCancelled else { return }
                // The app may have gone to the background during the pause.
                if let scene, scene.activationState != .foregroundActive { continue }
                self?.showCurrentPage()
                return
            }
        }
    }

    /// Settle at the final size before allowing layout to activate media.
    private func showCurrentPage() {
        appearanceTask = nil
        pendingEntrance = nil
        view.layoutIfNeeded()
        pagingView.scroll(toPage: state.index)
        pagingView.isUserInteractionEnabled = !state.isFinished
        isVisible = true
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
        deactivateContent()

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

    private func layoutFlow() {
        // Bounds and center remain well-defined while the presentation scales the content.
        // All page and control frames still use the root view's coordinates and safe area.
        presentationBackgroundView.frame = view.bounds
        presentationContentView.setLayoutFrame(view.bounds)

        // Lay out the controls and pages, then fit the sheet to them. The sheet's container is known by
        // now, including resizes that keep the same size class, and trait changes have reached every page.
        let sheetLayout = self.sheetLayout
        layoutControls(for: sheetLayout)
        updateSheetSize(for: sheetLayout)

        // Restore the page only once the viewport has a real size that differs from the last pass.
        let size = pagingView.bounds.size
        guard size.width > 0, size.height > 0, size != previousViewportSize else { return }
        previousViewportSize = size

        // Preserve identity across rotation and split-view resizing, including an
        // interrupted animated transition. Do not derive the new index from an old offset.
        // The pages were just laid out at the new width. Moving the offset in the same pass lets it
        // animate alongside them, so the current page stays aligned with the screen throughout.
        deactivateContent()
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

    /// Rounds the shared background and clips its content while floating as a sheet, concentric
    /// with the buttons inset from its edges. Full-screen presentations fill the display without
    /// inset corners.
    private func updateSheetCorners(buttonHeight: CGFloat, in environment: WelcomeControlsLayout.Environment) {
        // Round the background concentrically with the buttons as a sheet, or square it off when full screen.
        let radius = environment.isSheet
            ? WelcomeControlsLayout.sheetCornerRadius(buttonHeight: buttonHeight, inset: environment.sheetSpacing.cornerInset) : 0
        presentationBackgroundView.layer.cornerRadius = radius

        // Clip the view to the same corners, touching its layer only when the radius changes.
        guard view.layer.cornerRadius != radius else { return }
        view.layer.cornerRadius = radius
        view.layer.cornerCurve = .continuous
        view.layer.masksToBounds = radius > 0
    }

    /// How pages arrange their media and text. Short screens, which share one compact bar for the
    /// controls, and wide sheets place them side by side, except at accessibility text sizes, where
    /// the text keeps the full width and the page scrolls instead.
    private func pageArrangement(for sheetLayout: WelcomeSheetLayout) -> WelcomePageContentView.Arrangement {
        let isShort = traitCollection.verticalSizeClass == .compact
        return (isShort || sheetLayout.isWide) && !sheetLayout.usesAccessibilityText
            ? .sideBySide : .stacked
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
        let frames = layout.controls
        updateSheetCorners(buttonHeight: frames.back.height, in: environment)

        // Resize and reposition the pages for the current viewport and reading direction.
        pagingView.isRightToLeft = isRightToLeft
        pagingView.layoutPages(in: view.bounds)

        // Only an overflowing page may reclaim the navigation row, and it must still clear
        // whichever buttons are visible on that page: Back after the first, and Skip before the last.
        // Every page shares the sheet's margins, which match those it was measured with.
        let arrangement = pageArrangement(for: sheetLayout)
        let margins = sheetLayout.pageMargins
        for (index, content) in contentViews.enumerated() {
            var obstacles: [CGRect] = []
            if index > 0 { obstacles.append(frames.back) }
            if index < contentViews.count - 1 { obstacles.append(frames.skip) }
            content.geometry = layout.pageGeometry(navigationObstacles: obstacles)
            content.arrangement = arrangement
            content.margins = margins
        }

        // The new insets may change whether content flows beneath the footer.
        updateFooterBackground()
    }

    // MARK: - View Configuration

    /// Adds the pager beneath the controls added after it, and connects its paging events.
    private func configurePagingView() {
        pagingView.accessibilityIdentifier = "welcome.pages"
        pagingView.isRightToLeft = isRightToLeft
        presentationContentView.addSubview(pagingView)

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
            self?.sheetMeasurementInputs = nil
            self?.view.setNeedsLayout()
        }
        presentationContentView.addSubview(controlsView)
    }

    /// Refreshes the controls from the flow state and the visible scroll position.
    private func updateControls() {
        updateControlState()

        // Every page is in the scroll view, so keep VoiceOver on the current one rather than
        // letting it wander onto pages off screen.
        for (index, content) in contentViews.enumerated() {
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
        guard !state.isFinished else { return }

        // During Continue or Back, another tap carries on from that transition's destination.
        // Heading to the last page, the button already reads Get Started, but finishing before
        // that page arrives would skip past its options, so wait for it to land.
        if let destination = pageTransition.programmaticDestination {
            if destination < state.pages.count - 1 {
                navigate(to: destination + 1)
            }
            return
        }

        // A swipe in progress belongs to the user's finger.
        guard pageTransition == .idle else { return }

        // Complete the flow on the last page, otherwise move to the next one.
        if state.isLastPage {
            finish(state.complete())
        } else {
            navigate(to: state.index + 1)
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
        finish(state.skip())
    }

    // MARK: - Page Transitions

    /// Starts a button-driven transition and activates the destination only after scrolling settles.
    private func navigate(to index: Int) {
        guard !state.isFinished, state.pages.indices.contains(index),
              index != pageTransition.programmaticDestination else { return }

        // Continue or Back can redirect a transition already in motion, but a swipe in progress
        // belongs to the user's finger.
        if case .swiping = pageTransition { return }

        // Suspend media and swipes until the button transition has finished.
        deactivateContent()
        pageTransition = .programmatic(destination: index)
        pagingView.isScrollEnabled = false
        updateControls()

        // Jump straight to the destination and settle when motion is reduced or the flow is off screen.
        let destination = pagingView.offset(forPage: index)
        guard !UIAccessibility.isReduceMotionEnabled, isVisible else {
            pagingView.contentOffset = destination
            settleOnVisiblePage(announce: true)
            return
        }

        // Setting the offset inside a spring animation moves the pages along the spring. The scroll
        // view reports the change within the animation, so Back, Skip, and the footer's background
        // animate with the same timing. The pages stay in place throughout, so both remain visible.
        // Starting from the current state lets a later tap redirect the pages from where they are.
        UIView.animate(withDuration: Self.pageChangeDuration, delay: 0, usingSpringWithDamping: 1,
                       initialSpringVelocity: Self.pageChangeInitialVelocity,
                       options: [.allowUserInteraction, .beginFromCurrentState]) {
            self.pagingView.contentOffset = destination
        } completion: { [weak self] finished in
            // An interrupted transition is resolved by whatever interrupted it.
            guard finished, let self, self.pageTransition.programmaticDestination == index else { return }
            self.settleOnVisiblePage(announce: true)
        }

        // The scroll view reports only the destination offset for this animation, so the media's
        // entrance is timed from the spring's known shape instead.
        scheduleMediaReveal(on: index)
    }

    /// How long Continue and Back take to move between pages, in seconds.
    private static let pageChangeDuration: TimeInterval = 0.5

    /// How quickly Continue and Back start moving, as the share of the distance per second. A
    /// positive value starts the movement already in motion, like a page released from a flick.
    private static let pageChangeInitialVelocity: CGFloat = 1.5

    /// How long after Continue or Back the page change reaches `landingMediaRevealProgress` of its
    /// travel. UIKit turns the duration, damping, and velocity above into the same spring every
    /// time, whatever the distance, so this is a constant; it was measured from that spring, and
    /// needs measuring again if they change. The Continue entrance test checks it.
    private static let landingMediaRevealDelay: TimeInterval = 0.16

    /// Clears a transition's destination and restores navigation if the flow is still unfinished.
    private func stopTransition() {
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
        guard isVisible, pageTransition == .idle, !state.isFinished,
              pagingView.bounds.width > 0 else { return }

        // Only one page may be active at a time.
        let content = contentViews[state.index]
        if activeContent !== content {
            deactivateContent()
            activeContent = content
        }
        guard !content.isActive else { return }

        // Start the page's media, with the first page's entrance once, and fade the footer in as it ends.
        let entranceDuration = content.activate()
        controlsView.reveal(endingWith: entranceDuration)
    }

    /// Stops the active page's media and any unfinished entrance animation.
    private func deactivateContent() {
        // Leaving the page before its entrance finishes shows the footer straight away.
        if activeContent != nil {
            controlsView.finishEntrance()
        }

        // Stop the page's media and entrance, and leave no page active.
        activeContent?.deactivate()
        activeContent = nil
    }

    /// Shows the control bar's background only while the page in view has content flowing beneath
    /// it, switching mid-swipe as the next page becomes the one mostly on screen.
    private func updateFooterBackground() {
        guard !contentViews.isEmpty else { return }

        // The overlay waits for its entrance before revealing the background over obscured content.
        let depth = contentViews[pagingView.nearestPage].contentDepthBeneathControls
        controlsView.setShowsBackground(depth > 8, animated: isVisible)
    }

    // MARK: - Flow Completion

    /// Freezes interaction before handing a terminal outcome to the host. Ignores a `nil` outcome,
    /// which the state object returns when it doesn't accept the action.
    private func finish(_ outcome: WelcomeOutcome?) {
        guard let outcome else { return }

        // Stop the page's media and any transition still in progress.
        deactivateContent()
        stopTransition()

        // Freeze pending content even if the host keeps this controller visible.
        pagingView.isUserInteractionEnabled = false
        delegate?.welcomeViewController(self, didFinishWith: outcome)
    }

    // MARK: - Paging Events

    /// Suspends media and button navigation while the user is paging horizontally.
    private func swipeDidBegin() {
        guard !state.isFinished else { return }

        // Stop the active page's media while the user swipes.
        deactivateContent()

        // A new drag may catch a decelerating swipe; its old destination no longer applies.
        pageTransition = .swiping(destination: nil)
        updateControls()
    }

    /// Fades Back and Skip, and moves the dots and title, with the scroll position, so they follow a
    /// swipe or animated transition live. The flow's current page still changes only on settling.
    private func pagesDidScroll() {
        guard !state.isFinished else { return }

        // Fade Back and Skip, and blend the footer's background, with the scroll position.
        updateControlState()
        updateFooterBackground()

        // Start each arriving page's media entrance as it comes into view.
        revealArrivingMedia()
    }

    /// Notes where a swipe will land as soon as the user lets go, so the primary button's title
    /// changes while the page decelerates into place.
    private func swipeWillLand(on index: Int) {
        guard case .swiping = pageTransition, !state.isFinished else { return }
        pageTransition = .swiping(destination: index)
        updateControls()
        revealArrivingMedia()
    }

    // MARK: - Media Entrances

    /// How much of a page must be on screen while the user drags it before its media's entrance starts.
    private static let draggingMediaRevealShare: CGFloat = 0.6

    /// How far through a released swipe, or Continue or Back, the destination's media entrance
    /// starts, so it begins as the page arrives rather than after it has come to rest.
    private static let landingMediaRevealProgress: CGFloat = 0.8

    /// Starts the media entrance of any page arriving with a swipe. While the user drags, any
    /// page far enough on screen begins, even if the drag is later abandoned; once they let go,
    /// only the destination does, as it nears the end of its travel. Pages whose entrance has
    /// already played ignore this.
    private func revealArrivingMedia() {
        guard case .swiping(let destination) = pageTransition, !state.isFinished else { return }
        let position = pagingView.position

        // Released, only the destination begins, close to where it lands.
        if let destination {
            if visibleShare(ofPage: destination, at: position) >= Self.landingMediaRevealProgress {
                contentViews[destination].revealMedia()
            }
            return
        }

        // Dragging, any page far enough into view begins.
        for (index, content) in contentViews.enumerated()
        where visibleShare(ofPage: index, at: position) >= Self.draggingMediaRevealShare {
            content.revealMedia()
        }
    }

    /// How much of a page is on screen at the pager's fractional page position, as the share of
    /// the viewport it fills from zero to one.
    private func visibleShare(ofPage index: Int, at position: CGFloat) -> CGFloat {
        max(0, 1 - abs(position - CGFloat(index)))
    }

    /// Starts the destination's media entrance partway through Continue or Back, as the page
    /// arrives rather than after it has come to rest.
    private func scheduleMediaReveal(on index: Int) {
        guard contentViews[index].hasPendingMediaEntrance else { return }

        // Reveal the media only if the transition still heads to this page by then. A redirected
        // transition schedules its own destination, and one that has already settled, as without
        // animation, revealed the media as it did.
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(Self.landingMediaRevealDelay * 1_000_000_000))
            guard let self, self.pageTransition.programmaticDestination == index else { return }
            self.contentViews[index].revealMedia()
        }
    }

    /// Settles a swipe, or a scrolling animation UIKit ran itself, once the pages come to rest.
    /// Continue and Back settle when their own animation completes.
    private func pagesDidSettle() {
        guard pageTransition.programmaticDestination == nil else { return }
        settleOnVisiblePage(announce: true)
    }
}
