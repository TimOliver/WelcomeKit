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

    /// The animation the first page plays once per presentation, or `nil` for none.
    private let entrance: WelcomeEntrance?

    /// The horizontally paged container. It holds every page's content view side by side for the
    /// life of the flow, so nothing is removed mid-animation and each page keeps its own state.
    private let pagingScrollView = UIScrollView()

    /// Whether Continue or Back is animating between pages. Back and Skip stay unhidden until it
    /// finishes, so a fade-out completes rather than being cut short.
    private var isAnimatingPageChange = false

    /// Returns to the previous page. Hidden on the first page, and fades with the pages' scroll position.
    private let backButton = UIButton(type: .system)

    /// Ends the flow early. Hidden on the final page, and fades with the pages' scroll position.
    private let skipButton = UIButton(type: .system)

    /// The bottom of the row containing Back and Skip, which page content stays clear of.
    private var navigationRowMaxY: CGFloat = 0

    /// Whether Skip shows an icon in place of its title, as it does in the vertical bar's gutter.
    private var skipButtonShowsIcon = false

    /// In the bottom bar, the page indicator's frames in the view without and with Back beside it.
    private var pageIndicatorSlide: (withoutBack: CGRect, withBack: CGRect)?

    /// One content view per page for the life of the flow, so media is created once and option
    /// rows keep their own state.
    /// The first page is prepared for the entrance so it never appears before it animates in.
    private lazy var contentViews = state.pages.enumerated().map { index, page in
        let content = WelcomePageContentView(
            page: page,
            appearance: appearance,
            entrance: index == 0 ? entrance : nil
        ) { [weak self] optionID, selected in
            self?.state.setSelection(selected, optionID: optionID)
        }
        content.onContentPositionChange = { [weak self] in
            self?.updateFooterBackground()
        }
        return content
    }

    /// Advances to the next page, or completes the flow on the last page.
    private let primaryButton = UIButton(type: .system)

    /// The primary button's width at its last layout, to notice when it changes.
    private var lastPrimaryButtonWidth: CGFloat = 0

    /// Displays the current position without accepting navigation gestures.
    private let pageControl = UIPageControl()

    /// Contains the page indicator and primary button, which page content scrolls beneath.
    private let footerView = WelcomeFooterView()

    /// The footer's opacity during the first page's entrance, which its background also follows.
    private var footerEntranceVisibility: CGFloat = 1

    /// The settled page whose content lifecycle is active.
    private weak var activeContent: WelcomePageContentView?

    /// Whether the controller is on screen and may activate page media.
    private var isVisible = false

    /// Prevents button actions while a swipe or an animated button transition is in progress.
    private var isTransitioning = false

    /// The destination of a button transition, retained if resizing or dismissal interrupts it.
    private var programmaticTarget: Int?

    /// Where a released swipe will land, known as soon as the user lets go.
    private var swipeTarget: Int?

    /// The page the primary button's title describes: a transition's destination as soon as it's
    /// known, otherwise the settled page.
    private var primaryTitlePageIndex: Int {
        programmaticTarget ?? swipeTarget ?? state.index
    }

    /// The primary button's title for the page it currently describes.
    private var primaryTitle: String {
        primaryTitlePageIndex == state.pages.count - 1 ? strings.getStarted : strings.continue
    }

    /// The last page size, used to detect rotation and changes to the available window size.
    private var previousViewportSize: CGSize = .zero

    /// Whether the footer is hidden until the first page's entrance animation brings it in.
    private var isFooterAwaitingEntrance = false

    /// Waits until near the end of the entrance, then fades the footer in. Retained so it can be interrupted.
    private var footerEntranceTask: Task<Void, Never>?

    /// Fades the footer in, retained so it can be interrupted.
    private var footerEntranceAnimator: UIViewPropertyAnimator?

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
        state = WelcomeFlowState(pages: pages, animatesEntrance: entrance != nil)

        // Set up the UI state
        self.appearance = appearance ?? WelcomeAppearance()
        self.strings = strings
        self.entrance = entrance

        // Default override
        super.init(nibName: nil, bundle: nil)

        // Exiting a modal interactively would otherwise bypass the outcome contract.
        isModalInPresentation = true

        // Present as a centered sheet where there's room to show the app behind it, and full screen
        // where the width is compact. The flow supplies the sheet itself, since the system's form
        // sheet is attached to the bottom edge on some devices. UIKit holds the delegate weakly.
        sheetTransitioning.adaptationDelegate = presentationAdapter
        transitioningDelegate = sheetTransitioning
        super.modalPresentationStyle = .custom
    }

    // MARK: - Sheet Sizing

    /// The usual minimum sheet size. Smaller windows may give the sheet less room.
    private static let defaultSheetSize = CGSize(width: 540, height: 620)

    /// Narrow portrait windows keep more of the app visible around a stacked sheet.
    private static let smallSheetWindowWidth: CGFloat = 700

    /// The share of the available height a small portrait sheet may occupy. Taller pages scroll.
    private static let smallSheetHeightShare: CGFloat = 0.8

    /// The screen height below which no sheet can be tall enough for a stacked page, as on an
    /// iPad mini in landscape. The sheet then goes wide and lays its pages out side by side,
    /// keeping Back, Skip, and the primary button where they are.
    private static let shortSheetScreenHeight: CGFloat = 800

    /// The sheet's width on a short screen, which gives the side-by-side pages room for both
    /// columns. The sheet presentation limits it to the screen.
    private static let wideSheetWidth: CGFloat = 736

    /// Whether the sheet is on a short screen, so it's wide with side-by-side pages. Set during
    /// layout, once the presentation's container is known.
    private var isWideSheet = false

    /// The containing window's bounds and safe area, independent of the sheet's own size.
    private struct SheetSpace: Equatable {
        let bounds: CGRect
        let safeBounds: CGRect

        /// The same edge margin applied by the presentation controller.
        var availableBounds: CGRect {
            safeBounds.insetBy(dx: WelcomeSheetPresentationController.screenMargin,
                               dy: WelcomeSheetPresentationController.screenMargin)
        }
    }

    /// The last measured window geometry. Resizing can change it without changing a size class.
    private var previousSheetSpace: SheetSpace?

    /// Whether the host set a preferred content size of its own, which then takes precedence
    /// over the size measured from the pages.
    private var hasHostPreferredContentSize = false

    /// Distinguishes the flow applying its measured size from the host setting one.
    private var isApplyingMeasuredSheetSize = false

    /// Whether the sheet should be measured again on the next layout pass, once a trait change
    /// has reached every page's text.
    private var needsSheetSizeUpdate = false

    /// The flow's size when presented as a sheet. The flow measures this from its pages, so
    /// set it before presenting only to override that.
    public override var preferredContentSize: CGSize {
        get { super.preferredContentSize }
        set {
            super.preferredContentSize = newValue
            if !isApplyingMeasuredSheetSize {
                hasHostPreferredContentSize = true
            }
        }
    }

    /// A sheet has no safe area, but the measurement follows it wherever the flow is laid out.
    public override func viewSafeAreaInsetsDidChange() {
        super.viewSafeAreaInsetsDidChange()
        setNeedsSheetSizeUpdate()
    }

    /// Sizes the sheet to the flow unless the host chose a size: as wide as the content and its
    /// margins, and tall enough for the tallest page between the controls. Smaller portrait
    /// windows cap that height to leave the app visible around the sheet; taller pages scroll.
    private func updateSheetSize() {
        guard !hasHostPreferredContentSize else { return }
        isApplyingMeasuredSheetSize = true
        preferredContentSize = measuredSheetSize()
        isApplyingMeasuredSheetSize = false
    }

    /// Measures the sheet on the next layout pass rather than immediately. Labels rescale their
    /// fonts for their own traits, so measuring during a trait change would still see the old
    /// sizes until the change has reached every page.
    private func setNeedsSheetSizeUpdate() {
        needsSheetSizeUpdate = true
        view.setNeedsLayout()
    }

    /// Whether the screen is too short for a sheet to fit a stacked page, so the sheet goes wide.
    /// Only the flow's own sizing goes wide; a host that chose a size keeps it.
    private var shouldUseWideSheet: Bool {
        guard isPresentedAsSheet, !hasHostPreferredContentSize, let height = sheetScreenHeight else {
            return false
        }
        return height < Self.shortSheetScreenHeight
    }

    /// The containing screen's geometry when the flow presents as a sheet. Before presentation,
    /// the presenting controller's window stands in for the presentation container.
    private var sheetSpace: SheetSpace? {
        guard isPresentedAsSheet,
              let container = presentationController?.containerView
                ?? presentingViewController?.view.window ?? view.window else { return nil }
        return SheetSpace(bounds: container.bounds, safeBounds: container.bounds.inset(by: container.safeAreaInsets))
    }

    /// The height used to decide whether the sheet needs a side-by-side layout.
    private var sheetScreenHeight: CGFloat? { sheetSpace?.bounds.height }

    /// Whether a narrow portrait window should leave more of the app visible around the sheet.
    /// Accessibility text keeps the full available area, and host sizes always take precedence.
    private var usesSmallPortraitSheet: Bool {
        guard !hasHostPreferredContentSize, !isWideSheet,
              !traitCollection.preferredContentSizeCategory.isAccessibilityCategory,
              let space = sheetSpace else { return false }
        return space.bounds.width < Self.smallSheetWindowWidth && space.bounds.height > space.bounds.width
    }

    /// Updates the sheet when its window changes, even if it stays stacked and regular-width.
    private func updateSheetLayoutIfNeeded() {
        let wide = shouldUseWideSheet
        let space = sheetSpace
        guard wide != isWideSheet || space != previousSheetSpace else { return }
        isWideSheet = wide
        previousSheetSpace = space
        setNeedsSheetSizeUpdate()
    }

    /// Measures the sheet from the tallest page and the controls the sheet layout keeps around it.
    /// - Returns: The measured size, using the actual width the screen can offer. Wide sheets
    ///   fit their side-by-side pages; small portrait sheets cap their height and let pages scroll.
    private func measuredSheetSize() -> CGSize {
        let maximumContentWidth = max(1, appearance.maximumContentWidth)
        let horizontalMargins = WelcomePageContentView.horizontalMargin * 2
        var width = isWideSheet ? Self.wideSheetWidth
            : max(maximumContentWidth + horizontalMargins, Self.defaultSheetSize.width)
        if usesSmallPortraitSheet {
            width = min(width, Self.defaultSheetSize.width)
        }
        if let space = sheetSpace {
            width = min(width, max(0, space.availableBounds.width))
        }

        // Measure at the width the presentation will actually grant, so narrowing the sheet
        // accounts for wrapped text. Pages without media keep their stacked column in a wide sheet.
        let availableContentWidth = max(0, width - horizontalMargins)
        let stackedWidth = min(maximumContentWidth, availableContentWidth)
        let sideBySideWidth = min(availableContentWidth, WelcomePageContentView.maximumSideBySideWidth)
        let tallestPage = contentViews.enumerated().map { index, content in
            isWideSheet && pageArrangement == .sideBySide && state.pages[index].media != nil
                ? content.sideBySideHeight(forWidth: sideBySideWidth)
                : content.stackedHeight(forWidth: stackedWidth)
        }.max() ?? 0

        // The same room the sheet layout keeps for Back and Skip above the page, and for the
        // page indicator and primary button below it, matching standardFrames(in:).
        let rowHeight = max(44, navigationButtonSize(backButton).height, navigationButtonSize(skipButton).height)
        let top = view.safeAreaInsets.top + Self.sheetCornerInset + rowHeight + 8
        let controlWidth = min(max(200, appearance.maximumContentWidth), max(0, width - Self.footerEdgeMargin * 2))
        let progressHeight = ceil(pageControl.sizeThatFits(
            CGSize(width: controlWidth, height: .greatestFiniteMagnitude)).height)
        let bottom = Self.footerEdgeMargin + primaryButtonHeight(for: controlWidth) + 4 + progressHeight + 8

        var height = ceil(top + WelcomePageContentView.scrollingPadding * 2 + tallestPage + bottom)

        // A short screen can't grant the stacked height, so the sheet goes wide for side-by-side
        // pages instead, and only as tall as they need. The sheet is limited to what the screen allows.
        if !isWideSheet {
            height = max(height, Self.defaultSheetSize.height)
        }
        if usesSmallPortraitSheet, let space = sheetSpace {
            height = min(height, max(0, floor(space.availableBounds.height * Self.smallSheetHeightShare)))
        }
        return CGSize(width: width, height: height)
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

    /// Decides how the flow adapts to the size of the screen it's presented on.
    private let presentationAdapter = WelcomePresentationAdapter()

    /// Supplies the centered sheet the flow presents itself in by default.
    private let sheetTransitioning = WelcomeSheetTransitioningDelegate()

    /// How the flow is presented. Defaults to `.custom`: a sheet centered over the app that
    /// covers the full screen where the width is compact, as on a phone. Set `.fullScreen` or
    /// `.overFullScreen` to cover the screen everywhere, or another style to use the system's.
    public override var modalPresentationStyle: UIModalPresentationStyle {
        get { super.modalPresentationStyle }
        set {
            super.modalPresentationStyle = newValue
            presentationAdapter.requestedStyle = newValue
        }
    }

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
        view.addSubview(presentationBackgroundView)
        view.addSubview(presentationContentView)

        // Configure and scale all of the views
        configurePagingScrollView()
        configureNavigationButtons()
        configureControls()
        updateControls()
        updateSheetLayoutIfNeeded()
        updateSheetSize()
    }

    /// Restores the current page and activates its media once the controller is visible.
    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        isVisible = true
        view.layoutIfNeeded()
        pagingScrollView.contentOffset = contentOffset(forPage: state.index)
        settleOnVisiblePage(announce: false)
    }

    /// Stops media and resolves an interrupted transition so the next appearance starts on a settled page.
    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        isVisible = false
        deactivateContent()

        // Resolve an interrupted transition before the next appearance: a button transition keeps
        // its destination, and a swipe snaps to the nearest page.
        let target = programmaticTarget ?? nearestPageIndex()
        if isAnimatingPageChange {
            pagingScrollView.layer.removeAllAnimations()
        }
        state.move(to: target)
        pagingScrollView.contentOffset = contentOffset(forPage: state.index)
        stopTransition()
    }

    // MARK: - View Sizing & Layout

    /// Positions the controls and resizes each page while preserving the current or requested page's identity.
    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        // Bounds and center remain well-defined while the presentation scales the content.
        // All page and control frames still use the root view's coordinates and safe area.
        presentationBackgroundView.frame = view.bounds
        presentationContentView.bounds = view.bounds
        presentationContentView.center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)

        // The sheet's container is known by now, including changes that keep the same size class.
        updateSheetLayoutIfNeeded()
        updateSheetCorners()
        layoutControls()

        // A trait change has reached every page by now, so a deferred measurement sees the real text.
        if needsSheetSizeUpdate {
            needsSheetSizeUpdate = false
            updateSheetSize()
        }

        let size = pagingScrollView.bounds.size
        guard size.width > 0, size.height > 0, size != previousViewportSize else { return }
        previousViewportSize = size

        // Preserve identity across rotation and split-view resizing, including an
        // interrupted animated transition. Do not derive the new index from an old offset.
        let index = programmaticTarget ?? state.index
        deactivateContent()

        // Stop an interrupted Continue or Back spring, but otherwise leave the scroll view's
        // animations alone: rotation lays out inside its own animation, and removing that would
        // snap the scroll view to its new size while the pages still slide into their new places.
        if isAnimatingPageChange {
            pagingScrollView.layer.removeAllAnimations()
        }

        // The pages were just laid out at the new width. Moving the offset in the same pass lets it
        // animate alongside them, so the current page stays aligned with the screen throughout.
        state.move(to: index)
        pagingScrollView.contentOffset = contentOffset(forPage: index)

        stopTransition()
        activateCurrentContent()
    }

    /// Refreshes the primary button's font when the user's Dynamic Type size changes.
    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            configurePrimaryButtonFont()
            setNeedsSheetSizeUpdate()
        }

        // Rotating a phone changes its vertical size class, which moves the controls and rearranges
        // the pages. The layout runs inside the rotation's animation, so they move into place.
        view.setNeedsLayout()
    }

    /// Whether the screen is too short for separate top and bottom bars, as on a phone in landscape.
    /// All of the controls then share one bar, following the camera when it sits at the top.
    private var usesCompactBar: Bool {
        traitCollection.verticalSizeClass == .compact
    }

    /// Whether the flow is on screen as a sheet, so its top corners are the sheet's rounded
    /// corners rather than the screen's safe area. This asks the adapter with the presenting
    /// controller's traits, so the answer tracks folding and resizing.
    private var isPresentedAsSheet: Bool {
        guard let presenting = presentingViewController,
              presentationController is WelcomeSheetPresentationController else {
            return false
        }
        return presentationAdapter.presentsAsSheet(for: presenting.traitCollection)
    }

    /// How far Back and Skip sit from the top and sides of a sheet. It matches the primary
    /// button's margin from the bottom, and the sheet's corner radius follows from it, so every
    /// button sits concentric with the corner beside it.
    private static let sheetCornerInset: CGFloat = 24

    /// Rounds the shared background and clips its content while floating as a sheet, concentric
    /// with the inset buttons. Full-screen presentations fill the display without inset corners.
    private func updateSheetCorners() {
        let radius = isPresentedAsSheet ? Self.sheetCornerInset + navigationButtonSize(backButton).height / 2 : 0
        presentationBackgroundView.layer.cornerRadius = radius
        guard view.layer.cornerRadius != radius else { return }
        view.layer.cornerRadius = radius
        view.layer.cornerCurve = .continuous
        view.layer.masksToBounds = radius > 0
    }

    /// How pages arrange their media and text. Short screens and wide sheets place them side by
    /// side, except at accessibility text sizes, where the text keeps the full width and the page
    /// scrolls instead.
    private var pageArrangement: WelcomePageContentView.Arrangement {
        (usesCompactBar || isWideSheet) && !traitCollection.preferredContentSizeCategory.isAccessibilityCategory
            ? .sideBySide : .stacked
    }

    /// Positions the fixed controls inside the safe area and insets each page's content clear of them.
    private func layoutControls() {
        let safeBounds = view.bounds.inset(by: view.safeAreaInsets)
        updateNavigationButtonSize()

        // Where the system reserves a vertical bar, Back and Skip move into its gutter, giving the
        // page the full height of the safe area.
        let gutter = verticalBarGutter(in: safeBounds)
        setSkipButtonShowsIcon(gutter != nil)
        let placement = gutter.map { gutterPlacement(in: $0) }

        // The column of Back and Skip then becomes the content's edge on that side, so the controls
        // and the page keep the same margins from the buttons as from the opposite edge, rather
        // than adding them to the gutter.
        let layoutBounds = placement.map { contentBounds(in: safeBounds, besideGutterColumnAt: $0.centerX) }
            ?? safeBounds

        // On short screens the vertical bar is hidden, leaving its strip empty apart from what the
        // system still occludes, such as the camera. The compact bar lines up with the camera.
        let hiddenBarStrip = usesCompactBar ? verticalBarStrip(in: safeBounds) : nil
        let stripOcclusions = hiddenBarStrip.map { occludedRegions(in: $0) } ?? []
        let camera = stripOcclusions.min(by: { $0.width < $1.width })
        // Rotating the Duo with its spine down puts the camera at the top. The controls and
        // their background follow that edge together, leaving the page below the row.
        let barIsAtTop = camera.map { $0.midY < view.bounds.midY } ?? false

        // The bar's edge on that side moves to the camera, so its controls can sit beside the
        // hole-punch instead of keeping the full safe-area inset.
        var barBounds = layoutBounds
        if let camera, let hiddenBarStrip {
            if hiddenBarStrip.minX >= layoutBounds.maxX {
                barBounds.size.width = max(0, camera.minX - barBounds.minX)
            } else {
                barBounds.size.width = max(0, barBounds.maxX - camera.maxX)
                barBounds.origin.x = camera.maxX
            }
        }
        var frames = usesCompactBar
            ? compactBarFrames(in: barBounds, beside: camera, atTop: barIsAtTop)
            : standardFrames(in: layoutBounds, hasVerticalGutter: placement != nil)
        if let placement {
            let gutterFrames = navigationButtonFrames(at: placement, besidePrimary: frames.primary)
            frames.back = gutterFrames.back
            frames.skip = gutterFrames.skip
            frames.contentTop = safeBounds.minY + 8
        }

        backButton.frame = frames.back
        skipButton.frame = frames.skip

        // The background extends from the control row to its screen edge. A compact row at
        // the top needs a header-sized background, leaving the content below it visible.
        var footerTop = usesCompactBar
            ? min(frames.back.minY, frames.skip.minY, frames.progress.minY, frames.primary.minY) - 8
            : min(frames.progress.minY, frames.primary.minY) - 4
        if barIsAtTop {
            let barBottom = max(frames.back.maxY, frames.skip.maxY, frames.progress.maxY, frames.primary.maxY) + 8
            // The camera's reserved corner can extend slightly below the button row. Include
            // that clearance in the header so the page can use the full width underneath it.
            let occlusionBottom = stripOcclusions.filter { $0.minY < barBottom }.map(\.maxY).max() ?? 0
            footerView.frame = CGRect(x: 0, y: 0, width: view.bounds.width,
                                      height: max(barBottom, occlusionBottom))
        } else {
            // Match the top bar's corner clearance when the camera sits below the page.
            // Cover the whole reserved corner so it does not also need a side margin.
            if usesCompactBar {
                let occlusionTop = stripOcclusions.filter { $0.maxY > footerTop }.map(\.minY).min() ?? footerTop
                footerTop = min(footerTop, occlusionTop)
            }
            footerView.frame = CGRect(x: 0, y: footerTop, width: view.bounds.width,
                                      height: max(0, view.bounds.maxY - footerTop))
        }
        let footerOrigin = footerView.frame.origin
        primaryButton.frame = frames.primary.offsetBy(dx: -footerOrigin.x, dy: -footerOrigin.y)

        // Resizing the button inside a rotation's animation doesn't always reach its own layout,
        // which would leave the title where the old width centered it, so a button that changes
        // width lays out its title here, within the same animation.
        if abs(primaryButton.bounds.width - lastPrimaryButtonWidth) > 0.5 {
            lastPrimaryButtonWidth = primaryButton.bounds.width
            primaryButton.setNeedsLayout()
            primaryButton.layoutIfNeeded()
        }
        pageIndicatorSlide = frames.progressWithoutBack.map { (withoutBack: $0, withBack: frames.progress) }
        pageControl.frame = frames.progress.offsetBy(dx: -footerOrigin.x, dy: -footerOrigin.y)
        updatePageIndicatorPosition()

        // The pages fill the whole view, so content flows beneath the controls.
        layoutPages()

        // Each page scrolls beneath the controls, but keeps its content clear of them. When
        // the bar moves up, reserve its height above the page and free the space below it.
        let contentTop = barIsAtTop ? footerView.frame.maxY + 4 : frames.contentTop
        let contentBottom = barIsAtTop ? safeBounds.maxY - 8 : footerTop - 4

        // Reclaim the hidden system bar's strip wherever the page's usable height is clear.
        // Camera and corner regions above the page, or a home indicator below it, do not need
        // a full-height side margin once the top and bottom insets already keep them clear.
        var pageBounds = layoutBounds
        if let hiddenBarStrip {
            let usableStrip = CGRect(x: hiddenBarStrip.minX, y: contentTop,
                                     width: hiddenBarStrip.width, height: max(0, contentBottom - contentTop))
            if stripOcclusions.allSatisfy({ !$0.intersects(usableStrip) }) {
                pageBounds = pageBounds.union(hiddenBarStrip)
            }
        }
        let insets = UIEdgeInsets(top: contentTop,
                                  left: pageBounds.minX,
                                  bottom: max(0, view.bounds.maxY - contentBottom),
                                  right: max(0, view.bounds.maxX - pageBounds.maxX))
        let arrangement = pageArrangement

        // A page that would otherwise scroll may reclaim the top navigation spacing, keeping
        // clear of buttons at its initial scroll position. A gutter leaves a small gap to reclaim, with
        // neither button above the page. Back is hidden on the first page and Skip on the last.
        let navigationReserve = usesCompactBar ? 0 : max(0, frames.contentTop - safeBounds.minY)
        for (index, content) in contentViews.enumerated() {
            var obstacles: [CGRect] = []
            if navigationReserve > 0, placement == nil {
                if index > 0 { obstacles.append(frames.back) }
                if index < contentViews.count - 1 { obstacles.append(frames.skip) }
            }
            content.contentInsets = insets
            content.footerTop = barIsAtTop ? nil : footerTop
            content.headerBottom = barIsAtTop ? footerView.frame.maxY : nil
            content.arrangement = arrangement
            content.navigationReserve = navigationReserve
            content.navigationObstacles = obstacles
        }
        updateFooterBackground()
    }

    /// The frames of the controls in the view's coordinate space, and where page content may begin.
    private struct ControlFrames {
        var back: CGRect
        var skip: CGRect
        var progress: CGRect
        var primary: CGRect
        var contentTop: CGFloat

        /// Where the page indicator moves while Back is hidden, or `nil` if it stays in place.
        var progressWithoutBack: CGRect? = nil
    }

    /// Places Back and Skip in a row at the top, with the page indicator and a full-width primary
    /// button at the bottom.
    /// - Parameters:
    ///   - safeBounds: The region the page and footer lay out within.
    ///   - hasVerticalGutter: Whether Back and Skip sit in a column beside that region.
    /// - Returns: The controls' frames.
    private func standardFrames(in safeBounds: CGRect, hasVerticalGutter: Bool = false) -> ControlFrames {
        let maximumWidth = max(200, appearance.maximumContentWidth)
        let controlWidth = min(maximumWidth, max(0, safeBounds.width - Self.footerEdgeMargin * 2))
        let controlX = safeBounds.midX - controlWidth / 2

        // Back leads and Skip trails in a row at the top of the safe area, inset like bar items.
        // In a sheet they move in from the top and sides instead, to sit inside its rounded corners.
        let backSize = navigationButtonSize(backButton)
        let skipSize = navigationButtonSize(skipButton)
        let rowHeight = max(44, backSize.height, skipSize.height)
        let sideInset: CGFloat = isPresentedAsSheet ? Self.sheetCornerInset : 16
        let rowTop = safeBounds.minY + (isPresentedAsSheet ? Self.sheetCornerInset : 0)
        let leadingX = safeBounds.minX + sideInset
        let trailingX = safeBounds.maxX - sideInset
        let back = CGRect(x: isRightToLeft ? trailingX - backSize.width : leadingX,
                          y: rowTop + (rowHeight - backSize.height) / 2,
                          width: backSize.width, height: backSize.height)
        let skip = CGRect(x: isRightToLeft ? leadingX : trailingX - skipSize.width,
                          y: rowTop + (rowHeight - skipSize.height) / 2,
                          width: skipSize.width, height: skipSize.height)

        // The primary button grows vertically with its title, keeping the full translation visible.
        // In a sheet it sits as far from the bottom as from its sides, so the gaps match around the
        // sheet's corners. With Back beside it in a vertical gutter, use the same 24-point gap
        // from the screen edge. Other phones keep the margin above the home indicator's inset;
        // square screens without one use a smaller edge margin.
        let primaryHeight = primaryButtonHeight(for: controlWidth)
        let bottomMargin: CGFloat
        if isPresentedAsSheet || hasVerticalGutter {
            bottomMargin = Self.footerEdgeMargin
        } else if view.safeAreaInsets.bottom > 0 {
            bottomMargin = view.safeAreaInsets.bottom + Self.footerEdgeMargin
        } else {
            bottomMargin = 16
        }
        let primaryMaxY = view.bounds.maxY - bottomMargin
        let primary = CGRect(x: controlX, y: primaryMaxY - primaryHeight,
                             width: controlWidth, height: primaryHeight)

        // The page indicator's own height already pads its dots, so it needs little extra spacing.
        let progressHeight = ceil(pageControl.sizeThatFits(
            CGSize(width: controlWidth, height: .greatestFiniteMagnitude)).height)
        let progress = CGRect(x: controlX, y: primary.minY - 4 - progressHeight,
                              width: controlWidth, height: progressHeight)
        return ControlFrames(back: back, skip: skip, progress: progress, primary: primary,
                             contentTop: rowTop + rowHeight + 8)
    }

    /// The distance from the primary button to the sides and bottom of the screen.
    private static let footerEdgeMargin: CGFloat = 24

    /// Places every control in one compact bar: Back leading with the page indicator beside
    /// it, and Skip beside a wide primary button, trailing. The row can follow either edge.
    /// - Parameters:
    ///   - safeBounds: The region the bar lays out within.
    ///   - camera: The camera region beside the bar, if any. Controls line up with its center.
    ///   - atTop: Whether the camera places the row at the top rather than the bottom.
    /// - Returns: The controls' frames.
    private func compactBarFrames(in safeBounds: CGRect, beside camera: CGRect? = nil,
                                  atTop: Bool = false) -> ControlFrames {
        // Screen edges use the page's content margin; the camera needs only a 16-point gap.
        // Resolve its side before mirroring the row, since the camera itself does not move
        // when the interface changes to right-to-left.
        let cameraIsLeading = camera.map {
            isRightToLeft ? $0.midX > safeBounds.midX : $0.midX < safeBounds.midX
        }
        let leadingInset: CGFloat = cameraIsLeading == true ? 16 : WelcomePageContentView.horizontalMargin
        let trailingInset: CGFloat = cameraIsLeading == false ? 16 : WelcomePageContentView.horizontalMargin
        let leadingX = safeBounds.minX + leadingInset
        let trailingX = safeBounds.maxX - trailingInset
        let backSize = navigationButtonSize(backButton)
        let skipSize = navigationButtonSize(skipButton)
        let progressSize = pageControl.sizeThatFits(CGSize(width: safeBounds.width, height: .greatestFiniteMagnitude))
        let dotInset = pageIndicatorDotInset()

        // The primary button takes a third of the bar, so it keeps one width as its title
        // changes, but narrows rather than crowd the page indicator at its widest, beside Back.
        // On the narrowest bars it keeps a usable width regardless.
        let progressMaxX = leadingX + backSize.width + 16 - dotInset + ceil(progressSize.width)
        let roomForPrimary = trailingX - progressMaxX - 16 - skipSize.width - 12
        let preferredWidth = max(0, floor(safeBounds.width / 3))
        // The primary button matches Back and Skip's height, growing with them only for a title
        // that wraps at larger text sizes.
        let primaryWidth = min(preferredWidth, max(roomForPrimary, 120))
        let rowHeight = max(primaryButtonHeight(for: primaryWidth), backSize.height, skipSize.height)
        let primarySize = CGSize(width: primaryWidth, height: rowHeight)

        // Beside a camera, the row lines up with it while keeping 8 points from either edge.
        // The same limit protects a taller row at larger text sizes.
        let preferredMidY = camera?.midY ?? (atTop
            ? safeBounds.minY + 8 + rowHeight / 2
            : safeBounds.maxY - 8 - rowHeight / 2)
        let rowMidY = max(8 + rowHeight / 2, min(preferredMidY, view.bounds.maxY - 8 - rowHeight / 2))

        func frame(_ size: CGSize, leadingEdge x: CGFloat) -> CGRect {
            CGRect(x: x, y: rowMidY - size.height / 2, width: size.width, height: size.height)
        }

        // Lay the row out left to right, then mirror it for right-to-left interfaces.
        var back = frame(backSize, leadingEdge: leadingX)
        var primary = frame(primarySize, leadingEdge: trailingX - primarySize.width)
        var skip = frame(skipSize, leadingEdge: primary.minX - 12 - skipSize.width)

        // The page indicator groups with Back, its first dot just after it. Without Back, the
        // indicator moves into its place, its first dot in line with the page's content.
        var progress = frame(CGSize(width: ceil(progressSize.width), height: ceil(progressSize.height)),
                             leadingEdge: back.maxX + 16 - dotInset)
        var progressWithoutBack = progress
        progressWithoutBack.origin.x = leadingX - dotInset

        if isRightToLeft {
            let mirror = { (rect: CGRect) in
                CGRect(x: safeBounds.minX + safeBounds.maxX - rect.maxX, y: rect.minY,
                       width: rect.width, height: rect.height)
            }
            back = mirror(back)
            primary = mirror(primary)
            skip = mirror(skip)
            progress = mirror(progress)
            progressWithoutBack = mirror(progressWithoutBack)
        }
        return ControlFrames(back: back, skip: skip, progress: progress, primary: primary,
                             contentTop: safeBounds.minY + 8, progressWithoutBack: progressWithoutBack)
    }

    /// The distance from the page indicator's edge to the edge of its first dot. The indicator
    /// centers each dot in an equal slot and pads the row of slots at both ends.
    /// - Returns: The inset, used to line the dots up optically with nearby content.
    private func pageIndicatorDotInset() -> CGFloat {
        let oneDot = pageControl.size(forNumberOfPages: 1).width
        let slot = pageControl.size(forNumberOfPages: 2).width - oneDot
        return (oneDot - slot) / 2 + (slot - Self.pageIndicatorDotDiameter) / 2
    }

    /// The diameter of the system's default page indicator dot.
    private static let pageIndicatorDotDiameter: CGFloat = 8

    /// The strip between the view's edge and its safe area on the side where the system places a
    /// vertical bar, as on iPhone Duo.
    /// - Parameter safeBounds: The view's bounds inside its safe area.
    /// - Returns: The gutter, or `nil` where there's no vertical bar or it leaves too little room.
    private func verticalBarGutter(in safeBounds: CGRect) -> CGRect? {
        // On short screens the status bar is hidden. Every control shares a compact bar
        // beside the camera, which can sit at either the top or bottom after rotation.
        guard !usesCompactBar, let strip = verticalBarStrip(in: safeBounds) else { return nil }

        // The edge is reported even while the bar is hidden, so also require room for a button.
        return strip.width >= 44 ? strip : nil
    }

    /// The strip between the view's edge and its safe area on the side the system reserves for a
    /// vertical bar, whether or not the bar is currently shown.
    /// - Parameter safeBounds: The view's bounds inside its safe area.
    /// - Returns: The strip, or `nil` where the system never places a vertical bar.
    private func verticalBarStrip(in safeBounds: CGRect) -> CGRect? {
        #if compiler(>=6.4)
        guard #available(iOS 27.1, *) else { return nil }

        // The trait resolves to a layout direction, while the safe area is physical.
        let isOnLeft: Bool
        switch traitCollection.verticalBarEdge {
        case .leading: isOnLeft = !isRightToLeft
        case .trailing: isOnLeft = isRightToLeft
        default: return nil
        }
        let bounds = view.bounds
        let strip = isOnLeft
            ? CGRect(x: bounds.minX, y: safeBounds.minY,
                     width: safeBounds.minX - bounds.minX, height: safeBounds.height)
            : CGRect(x: safeBounds.maxX, y: safeBounds.minY,
                     width: bounds.maxX - safeBounds.maxX, height: safeBounds.height)
        return strip.width > 0 ? strip : nil
        #else
        return nil
        #endif
    }

    /// The regions the system occludes within a strip of the view, such as the camera housing.
    /// - Parameter strip: The part of the view to look in.
    /// - Returns: Each occluded region's frame, including the margin interactive content should keep.
    private func occludedRegions(in strip: CGRect) -> [CGRect] {
        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            return view.reservedRegions(kind: .occlusion).map(\.frame).filter { $0.intersects(strip) }
        }
        #endif
        return []
    }

    /// Places Skip at the top of the vertical bar's gutter, below the status bar, and Back at the
    /// bottom beside the primary button, both in line with the status bar. Keeping them apart avoids
    /// tapping one in place of the other.
    /// - Parameters:
    ///   - placement: Where controls fit in the gutter beside the safe area.
    ///   - primary: The primary button's frame, which Back is centered beside.
    /// - Returns: The frames of Back and Skip.
    private func navigationButtonFrames(at placement: (top: CGFloat, centerX: CGFloat),
                                        besidePrimary primary: CGRect) -> (back: CGRect, skip: CGRect) {
        let backSize = navigationButtonSize(backButton)
        let skipSize = navigationButtonSize(skipButton)
        let back = CGRect(x: placement.centerX - backSize.width / 2, y: primary.midY - backSize.height / 2,
                          width: backSize.width, height: backSize.height)

        // Never let Skip run into Back, even in a gutter too short to keep them apart.
        let skipY = min(placement.top, back.minY - 12 - skipSize.height)
        let skip = CGRect(x: placement.centerX - skipSize.width / 2, y: skipY,
                          width: skipSize.width, height: skipSize.height)
        return (back, skip)
    }

    /// The safe area with its edge beside the gutter moved to the column holding Back and Skip.
    /// - Parameters:
    ///   - safeBounds: The view's bounds inside its safe area.
    ///   - centerX: The horizontal center of the column of Back and Skip.
    /// - Returns: The region the footer and the page lay out their content within.
    private func contentBounds(in safeBounds: CGRect, besideGutterColumnAt centerX: CGFloat) -> CGRect {
        let columnWidth = max(navigationButtonSize(backButton).width, navigationButtonSize(skipButton).width)
        var bounds = safeBounds
        if centerX > safeBounds.midX {
            bounds.size.width = max(0, centerX - columnWidth / 2 - safeBounds.minX)
        } else {
            let minX = centerX + columnWidth / 2
            bounds.size.width = max(0, safeBounds.maxX - minX)
            bounds.origin.x = minX
        }
        return bounds
    }

    /// Where controls fit in the gutter around what the system shows at its top, such as the
    /// status bar and the camera housing.
    /// - Parameter gutter: The gutter beside the safe area.
    /// - Returns: The topmost position clear of the system's content, and the horizontal center
    ///   the status bar's items share.
    private func gutterPlacement(in gutter: CGRect) -> (top: CGFloat, centerX: CGFloat) {
        var top = gutter.minY
        var centerX = gutter.midX
        #if compiler(>=6.4)
        if #available(iOS 27.1, *) {
            // Each region's frame already includes the margin interactive content should keep.
            let regions = view.reservedRegions(kind: .occlusion).map(\.frame)
                .filter { $0.intersects(gutter) && $0.midY < gutter.midY }
            for region in regions {
                top = max(top, region.maxY)
            }

            // The status bar spans the gutter but centers its items on the camera housing, the
            // narrowest region, which needn't sit in the middle of the gutter.
            if let narrowest = regions.min(by: { $0.width < $1.width }) {
                centerX = narrowest.midX
            }
        }
        #endif
        return (top + 8, centerX)
    }

    /// Shows Skip as an icon, which fits the narrow gutter, or as its title. A double chevron
    /// reads as jumping ahead, pairs with Back's single chevron, and, unlike a close button, isn't
    /// expected on the final page, where Skip is hidden.
    /// - Parameter showsIcon: Whether to show the icon.
    private func setSkipButtonShowsIcon(_ showsIcon: Bool) {
        guard showsIcon != skipButtonShowsIcon else { return }
        skipButtonShowsIcon = showsIcon
        // The forward double chevron mirrors automatically in right-to-left interfaces.
        let image = showsIcon ? UIImage(systemName: "chevron.forward.2") : nil
        skipButton.configuration?.title = showsIcon ? nil : strings.skip
        skipButton.configuration?.image = image
        skipButton.largeContentImage = image
    }

    /// In a compact bar the primary button drops to the system's standard size, like Back and
    /// Skip beside it, so the row stays short on a short screen. Elsewhere it's large.
    private func updateNavigationButtonSize() {
        let size: UIButton.Configuration.Size = usesCompactBar ? .medium : .large
        guard primaryButton.configuration?.buttonSize != size else { return }
        primaryButton.configuration?.buttonSize = size
    }

    /// Measures a navigation button at its natural size, with at least a 44-point touch target.
    /// - Parameter button: Back or Skip.
    /// - Returns: The button's size.
    private func navigationButtonSize(_ button: UIButton) -> CGSize {
        let size = button.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: 44))
        return CGSize(width: max(44, ceil(size.width)), height: max(44, ceil(size.height)))
    }

    /// Measures the button with its configured title wrapped to a width, including its content padding.
    /// At standard text sizes this is the system's large button height, which Back and Skip share.
    private func primaryButtonHeight(for width: CGFloat) -> CGFloat {
        ceil(primaryButton.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
    }

    // MARK: - View Configuration

    /// Configures edge-to-edge horizontal paging between the fixed navigation and footer, with
    /// every page's content view added once for the life of the flow.
    private func configurePagingScrollView() {
        // Each page fills the viewport; vertical scrolling belongs to the page's content view.
        pagingScrollView.backgroundColor = .clear
        pagingScrollView.isPagingEnabled = true
        pagingScrollView.showsHorizontalScrollIndicator = false
        pagingScrollView.showsVerticalScrollIndicator = false
        pagingScrollView.alwaysBounceVertical = false
        pagingScrollView.contentInsetAdjustmentBehavior = .never
        pagingScrollView.delegate = self
        pagingScrollView.accessibilityIdentifier = "welcome.pages"
        for content in contentViews {
            pagingScrollView.addSubview(content)
        }
        presentationContentView.addSubview(pagingScrollView)
    }

    /// Places each page side by side in reading order, so the first page is on the right in
    /// right-to-left interfaces. Keeps the current offset; resizing restores the page separately.
    private func layoutPages() {
        // Assign only what has changed. Setting the content size, even to the same value, makes the
        // scroll view pull its offset back within bounds, which would cut short a rubber-band bounce
        // or a swipe's deceleration whenever a control update requests layout mid-scroll.
        if pagingScrollView.frame != view.bounds {
            pagingScrollView.frame = view.bounds
        }
        let size = pagingScrollView.bounds.size
        for (index, content) in contentViews.enumerated() {
            let frame = CGRect(origin: CGPoint(x: pageOriginX(forPage: index), y: 0), size: size)
            if content.frame != frame {
                content.frame = frame
            }
        }
        let contentSize = CGSize(width: size.width * CGFloat(contentViews.count), height: size.height)
        if pagingScrollView.contentSize != contentSize {
            pagingScrollView.contentSize = contentSize
        }
    }

    /// Creates Back and Skip as plain buttons, so they can fade in step with the pages. A
    /// standalone navigation bar can't animate its items, and earlier releases never show its background.
    private func configureNavigationButtons() {
        // The backward chevron mirrors automatically in right-to-left interfaces.
        let chevron = UIImage(systemName: "chevron.backward")
        var backConfiguration: UIButton.Configuration
        var skipConfiguration: UIButton.Configuration
        if #available(iOS 26.0, *) {
            // Liquid Glass controls use the system label color and, like the system's
            // back button, show the chevron alone.
            backConfiguration = .glass()
            skipConfiguration = .glass()
            backConfiguration.baseForegroundColor = .label
            skipConfiguration.baseForegroundColor = .label
        } else {
            // Earlier releases draw the same capsules over a blur, since the page scrolls under
            // them, with the system label color and the chevron alone to match.
            backConfiguration = .plain()
            skipConfiguration = .plain()
            for index in [0, 1] {
                var configuration = index == 0 ? backConfiguration : skipConfiguration
                configuration.baseForegroundColor = .label
                configuration.cornerStyle = .capsule
                configuration.background.visualEffect = UIBlurEffect(style: .systemThinMaterial)
                if index == 0 { backConfiguration = configuration } else { skipConfiguration = configuration }
            }
        }
        // The system's standard size, like bar items.
        backConfiguration.buttonSize = .medium
        skipConfiguration.buttonSize = .medium
        backConfiguration.image = chevron
        backConfiguration.preferredSymbolConfigurationForImage =
            UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        backConfiguration.contentInsets = .zero
        skipConfiguration.preferredSymbolConfigurationForImage =
            backConfiguration.preferredSymbolConfigurationForImage
        skipConfiguration.title = strings.skip
        // A little more room around Skip's title than the system gives a capsule.
        skipConfiguration.contentInsets.leading += 4
        skipConfiguration.contentInsets.trailing += 4

        // Like bar items, the titles don't grow with Dynamic Type. The Large Content
        // Viewer shows them enlarged when people with large text sizes press and hold.
        let font = UIFont.systemFont(ofSize: 19, weight: .regular)
        let fixedFont = UIConfigurationTextAttributesTransformer { attributes in
            var result = attributes
            result.font = font
            return result
        }
        backConfiguration.titleTextAttributesTransformer = fixedFont
        skipConfiguration.titleTextAttributesTransformer = fixedFont

        let buttons: [(UIButton, UIButton.Configuration, String, String, Selector)] = [
            (backButton, backConfiguration, strings.back, "welcome.back", #selector(goBack)),
            (skipButton, skipConfiguration, strings.skip, "welcome.skip", #selector(skip))
        ]
        for (button, configuration, title, identifier, action) in buttons {
            button.configuration = configuration
            button.accessibilityIdentifier = identifier
            button.accessibilityLabel = title
            button.showsLargeContentViewer = true
            button.largeContentTitle = title
            button.addInteraction(UILargeContentViewerInteraction())
            button.addTarget(self, action: action, for: .touchUpInside)
            presentationContentView.addSubview(button)
        }
        backButton.largeContentImage = chevron

        // The chevron alone is shorter than Skip's title, and a button's background only reaches
        // its natural size, so Back is padded out to the same 44-point circle that Skip's capsule
        // reaches, rather than drawing a smaller background inside its touch target.
        // Measured twice: the style's minimum size masks the chevron's true size on the first pass.
        var insets = NSDirectionalEdgeInsets.zero
        for _ in 0..<2 {
            backButton.configuration?.contentInsets = insets
            let natural = backButton.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude,
                                                         height: CGFloat.greatestFiniteMagnitude))
            insets.top += max(0, (44 - natural.height) / 2)
            insets.bottom = insets.top
            insets.leading += max(0, (44 - natural.width) / 2)
            insets.trailing = insets.leading
        }
        backButton.configuration?.contentInsets = insets
    }

    /// Creates the footer containing page progress and the primary action.
    private func configureControls() {
        // Use a filled capsule for Continue and Get Started, with space for larger text.
        var configuration = UIButton.Configuration.filled()
        // An unset background color lets UIKit use the button's inherited tint.
        configuration.baseForegroundColor = appearance.buttonTextColor
        configuration.cornerStyle = .capsule
        configuration.buttonSize = .large
        configuration.titleAlignment = .center
        configuration.titleLineBreakMode = .byWordWrapping
        primaryButton.configuration = configuration
        primaryButton.accessibilityIdentifier = "welcome.primary"
        primaryButton.addTarget(self, action: #selector(advance), for: .touchUpInside)

        // Progress is informational; buttons and horizontal swipes drive navigation.
        pageControl.numberOfPages = state.pages.count
        pageControl.currentPageIndicatorTintColor = appearance.titleColor
        pageControl.pageIndicatorTintColor = appearance.captionColor.withAlphaComponent(0.35)
        pageControl.isUserInteractionEnabled = false
        pageControl.accessibilityTraits = .staticText
        pageControl.accessibilityIdentifier = "welcome.progress"

        footerView.addSubview(pageControl)
        footerView.addSubview(primaryButton)
        presentationContentView.addSubview(footerView)

        // On short screens Back and Skip join the footer's bar, so keep them above its background.
        presentationContentView.bringSubviewToFront(backButton)
        presentationContentView.bringSubviewToFront(skipButton)

        configurePrimaryButtonFont()

        // Like the first page, the footer starts hidden so it doesn't appear before the entrance.
        // VoiceOver skips the entrance, so the footer is shown immediately.
        if entrance != nil, !UIAccessibility.isVoiceOverRunning {
            isFooterAwaitingEntrance = true
            setFooterAlpha(0)
        }
    }

    /// Lets the primary button configuration apply its scaled title font across state changes.
    private func configurePrimaryButtonFont() {
        let headlineFont = UIFont.preferredFont(forTextStyle: .headline, compatibleWith: traitCollection)
        primaryButton.configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var result = attributes
            result.font = headlineFont
            return result
        }
        primaryButton.titleLabel?.adjustsFontForContentSizeCategory = true
        primaryButton.titleLabel?.numberOfLines = 0
        primaryButton.titleLabel?.textAlignment = .center
        view.setNeedsLayout()
    }

    /// Refreshes the controls from the flow state and the visible scroll position.
    private func updateControls() {
        updateNavigationButtonVisibility()
        // The title follows a transition's destination, so it changes when a swipe is released or a
        // button is tapped, rather than when the page lands.
        primaryButton.configuration?.title = primaryTitle

        // Rapid swipes can interrupt deceleration before any page settles. Keep the indicator
        // on the visible page when a drag starts or ends, just as it is while scrolling.
        pageControl.currentPage = nearestPageIndex()

        // Every page is in the scroll view, so keep VoiceOver on the current one rather than
        // letting it wander onto pages off screen.
        for (index, content) in contentViews.enumerated() {
            content.accessibilityElementsHidden = index != state.index
        }

        // Controls stay enabled during transitions so nothing flickers at the edges of the screen
        // between swipes. Each action decides what a tap mid-transition does. Only a finished
        // flow disables them.
        let enabled = !state.isFinished
        backButton.isEnabled = enabled
        skipButton.isEnabled = enabled
        primaryButton.isEnabled = enabled
        view.setNeedsLayout()
    }

    // MARK: - Navigation Actions

    /// Fades Back in after the first page and Skip out before the last, following the pages'
    /// scroll position so both change in step with a swipe or an animated transition.
    private func updateNavigationButtonVisibility() {
        let position = pagePosition()
        let lastIndex = CGFloat(state.pages.count - 1)
        let entrance = footerEntranceVisibility
        setVisibility(min(max(position, 0), 1) * entrance, of: backButton)
        setVisibility(min(max(lastIndex - position, 0), 1) * entrance, of: skipButton)
        updatePageIndicatorPosition()
    }

    /// Slides the page indicator between Back's place and its own as Back fades, following the
    /// pages' scroll position so it moves in step with a swipe or an animated transition.
    private func updatePageIndicatorPosition() {
        guard let slide = pageIndicatorSlide else { return }
        let progress = min(max(pagePosition(), 0), 1)
        let x = slide.withoutBack.minX + (slide.withBack.minX - slide.withoutBack.minX) * progress
        let footerOrigin = footerView.frame.origin
        pageControl.frame = CGRect(x: x - footerOrigin.x, y: slide.withBack.minY - footerOrigin.y,
                                   width: slide.withBack.width, height: slide.withBack.height)
    }

    /// Sets a navigation button's opacity, removing it from hit testing and VoiceOver once it's invisible.
    /// During Continue or Back the opacity animates, so the button is only hidden once that finishes.
    /// - Parameters:
    ///   - alpha: The button's opacity.
    ///   - button: Back or Skip.
    private func setVisibility(_ alpha: CGFloat, of button: UIButton) {
        button.alpha = alpha
        if alpha >= 0.01 {
            button.isHidden = false
        } else if !isAnimatingPageChange {
            button.isHidden = true
        }
    }

    /// The page at the center of the viewport, including how far it is through a transition.
    /// - Returns: A fractional index in the configured page order, or the settled page before layout.
    private func pagePosition() -> CGFloat {
        pagePosition(atContentOffsetX: pagingScrollView.contentOffset.x)
    }

    /// The page shown at a horizontal content offset, including how far it is between pages.
    /// - Parameter offsetX: A horizontal content offset of the paging scroll view.
    /// - Returns: A fractional index in the configured page order, or the settled page before layout.
    private func pagePosition(atContentOffsetX offsetX: CGFloat) -> CGFloat {
        let width = pagingScrollView.bounds.width
        guard width > 0 else { return CGFloat(state.index) }

        // Pages run in reverse in right-to-left interfaces, with the first page at the far end.
        let position = offsetX / width
        return isRightToLeft ? CGFloat(state.pages.count - 1) - position : position
    }

    /// The page closest to the center of the viewport.
    /// - Parameter offsetX: A horizontal content offset, or the current one when `nil`.
    /// - Returns: A valid page index.
    private func nearestPageIndex(atContentOffsetX offsetX: CGFloat? = nil) -> Int {
        let position = pagePosition(atContentOffsetX: offsetX ?? pagingScrollView.contentOffset.x)
        return min(max(Int(position.rounded()), 0), state.pages.count - 1)
    }

    /// Whether pages run from right to left.
    private var isRightToLeft: Bool {
        view.effectiveUserInterfaceLayoutDirection == .rightToLeft
    }

    /// The horizontal position of a page within the paging scroll view's content.
    /// - Parameter index: A page index in the configured order.
    /// - Returns: The page's leading edge in content coordinates.
    private func pageOriginX(forPage index: Int) -> CGFloat {
        let slot = isRightToLeft ? state.pages.count - 1 - index : index
        return CGFloat(slot) * pagingScrollView.bounds.width
    }

    /// The content offset that shows a page.
    /// - Parameter index: A page index in the configured order.
    /// - Returns: The content offset with that page filling the viewport.
    private func contentOffset(forPage index: Int) -> CGPoint {
        CGPoint(x: pageOriginX(forPage: index), y: 0)
    }

    /// Advances one page, or returns the final answers when Get Started is tapped.
    @objc private func advance() {
        guard !state.isFinished else { return }

        // During Continue or Back, another tap carries on from that transition's destination.
        // Heading to the last page, the button already reads Get Started, but finishing before
        // that page arrives would skip past its options, so wait for it to land.
        if let destination = programmaticTarget, isAnimatingPageChange {
            if destination < state.pages.count - 1 {
                navigate(to: destination + 1)
            }
            return
        }

        // A swipe in progress belongs to the user's finger.
        guard !isTransitioning else { return }
        if state.isLastPage {
            finish(state.complete())
        } else {
            navigate(to: state.index + 1)
        }
    }

    /// Returns to the previous page, or to the one before a transition's destination while
    /// Continue or Back is still moving.
    @objc private func goBack() {
        navigate(to: (isAnimatingPageChange ? programmaticTarget : nil).map { $0 - 1 } ?? state.index - 1)
    }

    /// Ends an unfinished flow without returning its pending answers.
    /// Skipping is valid from any page, so it may interrupt a swipe.
    @objc private func skip() {
        finish(state.skip())
    }

    // MARK: - Page Transitions

    /// Starts a button-driven transition and activates the destination only after scrolling settles.
    /// - Parameter index: The destination's position in the configured page list.
    private func navigate(to index: Int) {
        guard !state.isFinished, state.pages.indices.contains(index), index != programmaticTarget else { return }

        // Continue or Back can redirect a transition already in motion, but a swipe in progress
        // belongs to the user's finger.
        guard !isTransitioning || isAnimatingPageChange else { return }

        // Suspend media and further navigation until this transition has finished.
        deactivateContent()
        programmaticTarget = index
        isTransitioning = true
        pagingScrollView.isScrollEnabled = false
        updateControls()

        let destination = contentOffset(forPage: index)
        guard !UIAccessibility.isReduceMotionEnabled, isVisible else {
            pagingScrollView.contentOffset = destination
            settleOnVisiblePage(announce: true)
            return
        }

        // Setting the offset inside a spring animation moves the pages along the spring. The scroll
        // view reports the change within the animation, so Back, Skip, and the footer's background
        // animate with the same timing. The pages stay in place throughout, so both remain visible.
        // Starting from the current state lets a later tap redirect the pages from where they are.
        isAnimatingPageChange = true
        UIView.animate(withDuration: Self.pageChangeDuration, delay: 0, usingSpringWithDamping: 1,
                       initialSpringVelocity: Self.pageChangeInitialVelocity,
                       options: [.allowUserInteraction, .beginFromCurrentState]) {
            self.pagingScrollView.contentOffset = destination
        } completion: { [weak self] finished in
            // An interrupted transition is resolved by whatever interrupted it.
            guard finished, let self, self.programmaticTarget == index else { return }
            self.settleOnVisiblePage(announce: true)
        }
    }

    /// How long Continue and Back take to move between pages, in seconds.
    private static let pageChangeDuration: TimeInterval = 0.5

    /// How quickly Continue and Back start moving, as the share of the distance per second. A
    /// positive value starts the movement already in motion, like a page released from a flick.
    private static let pageChangeInitialVelocity: CGFloat = 1.5

    /// Clears a transition's destination and restores navigation if the flow is still unfinished.
    private func stopTransition() {
        programmaticTarget = nil
        swipeTarget = nil
        isTransitioning = false
        isAnimatingPageChange = false
        pagingScrollView.isScrollEnabled = !state.isFinished
        updateControls()
    }

    /// Commits the settled page, restores its answers, and optionally moves VoiceOver focus to its heading.
    /// - Parameter announce: Whether to announce the page after a user-initiated transition.
    private func settleOnVisiblePage(announce: Bool) {
        guard !state.isFinished else { return }

        // Button navigation has an explicit destination; swipes resolve to the nearest page.
        let index = programmaticTarget ?? nearestPageIndex()
        state.move(to: index)
        stopTransition()
        activateCurrentContent()

        if announce, isVisible {
            UIAccessibility.post(notification: .screenChanged, argument: activeContent?.headingAccessibilityElement)
        }
    }

    // MARK: - Page Content Lifecycle

    /// Activates only the settled, visible page and grants the first page its one-time entrance animation.
    private func activateCurrentContent() {
        guard isVisible, !isTransitioning, !state.isFinished, pagingScrollView.bounds.width > 0 else { return }
        let content = contentViews[state.index]

        // Only one page may be active at a time.
        if activeContent !== content {
            deactivateContent()
            activeContent = content
        }
        guard !content.isActive else { return }

        let entranceDuration = content.activate(animatingEntrance: state.consumeEntranceAnimation())
        revealFooter(endingWith: entranceDuration)
    }

    /// Stops the active page's media and any unfinished entrance animation.
    private func deactivateContent() {
        // Leaving the page before its entrance finishes shows the footer straight away.
        if activeContent != nil {
            finishFooterEntrance()
        }
        activeContent?.deactivate()
        activeContent = nil
    }

    // MARK: - Footer Entrance

    /// Fades the footer in over the final moments of the first page's entrance.
    /// - Parameter entranceDuration: How long the page's entrance runs, or zero to show the footer now.
    private func revealFooter(endingWith entranceDuration: TimeInterval) {
        guard isFooterAwaitingEntrance, footerEntranceTask == nil, footerEntranceAnimator == nil else { return }
        guard entranceDuration > 0 else {
            finishFooterEntrance()
            return
        }

        // A plain fade, starting shortly before the content settles and finishing just after.
        // The delay is a task rather than the animator's own delay, which would set the final
        // opacity straight away and leave the invisible button tappable until the fade begins.
        let delay = max(0, entranceDuration - 0.4)
        let fadeDuration = min(0.6, entranceDuration)
        footerEntranceTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            guard !Task.isCancelled, let self else { return }
            self.footerEntranceTask = nil
            self.startFooterFade(duration: fadeDuration)
        }
    }

    /// Starts the footer's fade to full opacity.
    ///
    /// Kept synchronous rather than awaiting the animator's completion, since `finishFooterEntrance()`
    /// stops the animator without running completions, which would leave an awaiting task suspended.
    /// - Parameter duration: How long the fade runs.
    private func startFooterFade(duration: TimeInterval) {
        // Fades run at a constant rate throughout the flow; easing reads unevenly on opacity.
        let animator = UIViewPropertyAnimator(duration: duration, curve: .linear) { [weak self] in
            self?.setFooterAlpha(1)
        }
        animator.addCompletion { [weak self] _ in
            self?.footerEntranceAnimator = nil
            self?.isFooterAwaitingEntrance = false
        }
        footerEntranceAnimator = animator
        animator.startAnimation()
    }

    /// Ends any footer fade and shows the footer at full opacity.
    private func finishFooterEntrance() {
        guard isFooterAwaitingEntrance else { return }
        footerEntranceTask?.cancel()
        footerEntranceTask = nil
        if let animator = footerEntranceAnimator, animator.state == .active {
            animator.stopAnimation(true)
        }
        footerEntranceAnimator = nil
        isFooterAwaitingEntrance = false
        setFooterAlpha(1)
    }

    /// Sets the opacity of the page indicator and primary button together.
    /// - Parameter alpha: The footer's opacity.
    private func setFooterAlpha(_ alpha: CGFloat) {
        pageControl.alpha = alpha
        primaryButton.alpha = alpha
        footerEntranceVisibility = alpha
        updateFooterBackground()

        // Back and Skip fade in with the primary button, rather than appearing before it.
        updateNavigationButtonVisibility()
    }

    /// Shows the control bar's background only while page content flows beneath it. Mid-swipe, it
    /// blends between the two pages on screen, switching once the blend passes halfway.
    private func updateFooterBackground() {
        guard !contentViews.isEmpty else { return }

        let lastIndex = contentViews.count - 1
        let position = min(max(pagePosition(), 0), CGFloat(lastIndex))
        let lower = Int(position.rounded(.down))
        let upper = min(lower + 1, lastIndex)
        let progress = position - CGFloat(lower)

        // Each page's own visibility, so a page with a lot of overflow can't dominate the blend.
        func visibility(of content: WelcomePageContentView) -> CGFloat {
            min(max(content.contentDepthBeneathControls / 16, 0), 1)
        }
        let blended = visibility(of: contentViews[lower]) * (1 - progress)
            + visibility(of: contentViews[upper]) * progress
        footerView.setShowsBackground(blended * footerEntranceVisibility > 0.5, animated: isVisible)
    }

    // MARK: - Flow Completion

    /// Freezes interaction before handing a terminal outcome to the host.
    /// - Parameter outcome: The state object's result, or `nil` if the action was not accepted.
    private func finish(_ outcome: WelcomeOutcome?) {
        guard let outcome else { return }
        deactivateContent()
        stopTransition()

        // Freeze pending content even if the host keeps this controller visible.
        pagingScrollView.isUserInteractionEnabled = false
        delegate?.welcomeViewController(self, didFinishWith: outcome)
    }
}

// MARK: - Scroll View Delegate

extension WelcomeViewController: UIScrollViewDelegate {

    /// Suspends media and button navigation while the user is paging horizontally.
    public func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        guard scrollView === pagingScrollView, !state.isFinished else { return }

        deactivateContent()
        isTransitioning = true
        updateControls()
    }

    /// Fades Back and Skip and moves the page indicator with the scroll position, so they follow a
    /// swipe or animated transition live. The flow's current page still changes only on settling.
    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === pagingScrollView, !state.isFinished else { return }
        updateNavigationButtonVisibility()
        updateFooterBackground()

        let index = nearestPageIndex()
        if index != pageControl.currentPage {
            pageControl.currentPage = index
        }
    }

    /// Notes where a swipe will land as soon as the user lets go, so the primary button's title
    /// changes while the page decelerates into place.
    public func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint,
                                          targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        guard scrollView === pagingScrollView, isTransitioning, !state.isFinished else { return }
        swipeTarget = nearestPageIndex(atContentOffsetX: targetContentOffset.pointee.x)
        updateControls()
    }

    /// Settles a swipe immediately when it ends without deceleration.
    public func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if scrollView === pagingScrollView, !decelerate {
            settleOnVisiblePage(announce: true)
        }
    }

    /// Settles a swipe after its remaining momentum has stopped.
    public func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        if scrollView === pagingScrollView {
            settleOnVisiblePage(announce: true)
        }
    }

    /// Settles a scrolling animation UIKit runs itself, such as VoiceOver's three-finger page scroll.
    /// Continue and Back settle when their own animation completes.
    public func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        if scrollView === pagingScrollView, !isAnimatingPageChange {
            settleOnVisiblePage(announce: true)
        }
    }
}
