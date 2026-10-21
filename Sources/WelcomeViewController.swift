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
/// The default custom presentation floats at regular widths and covers compact windows.
/// Set `modalPresentationStyle` to `.fullScreen` to cover every window, or choose another system style.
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

    /// Returns to the previous page. Hidden on the first page, and fades with the pages' scroll position.
    private let backButton = UIButton(type: .system)

    /// Ends the flow early. Hidden on the final page, and fades with the pages' scroll position.
    private let skipButton = UIButton(type: .system)

    /// Whether Skip shows an icon in place of its title, as it does in the vertical bar's gutter.
    private var skipButtonShowsIcon = false

    /// In a compact bar, the page indicator's frames in the view without and with Back beside it.
    private var pageIndicatorSlide: (withoutBack: CGRect, withBack: CGRect)?

    /// One content view per page for the life of the flow, so media is created once and option
    /// rows keep their own state.
    /// The first page is prepared for the entrance so it never appears before it animates in.
    private lazy var contentViews = state.pages.enumerated().map { index, page in
        // Create the page, giving only the first one the entrance, and record option changes as they happen.
        let content = WelcomePageContentView(
            page: page,
            appearance: appearance,
            entrance: index == 0 ? entrance : nil
        ) { [weak self] optionID, selected in
            self?.state.setSelection(selected, optionID: optionID)
        }

        // Re-evaluate the footer's background whenever the page's content scrolls beneath it.
        content.onContentPositionChange = { [weak self] in
            self?.updateFooterBackground()
        }
        return content
    }

    /// Advances to the next page, or completes the flow on the last page.
    private let primaryButton = UIButton(type: .system)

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

    /// The page movement currently in progress, including its destination once known.
    private var pageTransition: WelcomePageTransition = .idle

    /// The title follows a transition's destination once known, otherwise the settled page.
    private var primaryTitle: String {
        let index = pageTransition.destination ?? state.index
        return index == state.pages.count - 1 ? strings.getStarted : strings.continue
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
        transitioningDelegate = sheetTransitioning
        modalPresentationStyle = .custom
    }

    // MARK: - Sheet Sizing

    /// The last window and sizing policy, captured together so resizing can invalidate measurement
    /// even without a size-class change. A host's preferred size takes precedence over this policy.
    private var sheetLayout = WelcomeSheetLayout()

    /// Short floating sheets give media and text separate columns.
    private var isWideSheet: Bool { sheetLayout.isWide }

    /// Whether the host set a preferred content size of its own, which then takes precedence
    /// over the size measured from the pages.
    private var hasHostPreferredContentSize = false

    /// Whether the sheet should be measured again on the next layout pass, once a trait change
    /// has reached every page's text.
    private var needsSheetSizeUpdate = false

    /// The flow's size when presented as a sheet. The flow measures this from its pages, so
    /// set it before presenting only to override that.
    public override var preferredContentSize: CGSize {
        get { super.preferredContentSize }
        set {
            super.preferredContentSize = newValue
            hasHostPreferredContentSize = true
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
        super.preferredContentSize = measuredSheetSize()
    }

    /// Measures the sheet on the next layout pass rather than immediately. Labels rescale their
    /// fonts for their own traits, so measuring during a trait change would still see the old
    /// sizes until the change has reached every page.
    private func setNeedsSheetSizeUpdate() {
        needsSheetSizeUpdate = true
        view.setNeedsLayout()
    }

    /// Updates the sheet when its window changes, even if it stays stacked and regular-width.
    private func updateSheetLayoutIfNeeded() {
        // Before presentation, the presenting window stands in for the eventual container.
        var space: WelcomeSheetLayout.Space?
        if isPresentedAsSheet,
           let container = presentationController?.containerView
            ?? presentingViewController?.view.window ?? view.window {
            space = WelcomeSheetLayout.Space(bounds: container.bounds,
                                            safeBounds: container.bounds.inset(by: container.safeAreaInsets))
        }

        // Measure again only when the window or sizing policy has actually changed.
        let layout = WelcomeSheetLayout(space: space, hasHostPreferredContentSize: hasHostPreferredContentSize,
                                        usesAccessibilityText: traitCollection.preferredContentSizeCategory.isAccessibilityCategory)
        guard layout != sheetLayout else { return }
        sheetLayout = layout
        setNeedsSheetSizeUpdate()
    }

    /// Measures the sheet from the tallest page and the controls the sheet layout keeps around it.
    /// - Returns: The measured size, using the actual width the screen can offer. Wide sheets
    ///   fit their side-by-side pages; small portrait sheets cap their height and let pages scroll.
    private func measuredSheetSize() -> CGSize {
        // Find the sheet's width from the content width and its margins, within the space available.
        let maximumContentWidth = max(1, appearance.maximumContentWidth)
        let width = sheetLayout.width(forContentWidth: maximumContentWidth,
                                      horizontalMargin: WelcomePageContentView.horizontalMargin)

        // Measure at the width the presentation will actually grant, so narrowing the sheet
        // accounts for wrapped text. Pages without media keep their stacked column in a wide sheet.
        let availableContentWidth = max(0, width - WelcomePageContentView.horizontalMargin * 2)
        let stackedWidth = min(maximumContentWidth, availableContentWidth)
        let sideBySideWidth = min(availableContentWidth, WelcomePageContentView.maximumSideBySideWidth)
        let tallestPage = contentViews.enumerated().map { index, content in
            isWideSheet && pageArrangement == .sideBySide && state.pages[index].media != nil
                ? content.sideBySideHeight(forWidth: sideBySideWidth)
                : content.stackedHeight(forWidth: stackedWidth)
        }.max() ?? 0

        // Lay the controls out in a sheet of this width to find the space they leave the pages.
        // Their clearances don't depend on the sheet's height, so the default height will do.
        let environment = WelcomeControlsLayout.Environment(
            bounds: CGRect(origin: .zero, size: CGSize(width: width, height: WelcomeSheetLayout.defaultSize.height)),
            safeAreaInsets: view.safeAreaInsets, isCompact: false, isSheet: true, isRightToLeft: isRightToLeft
        )
        let insets = controlsLayout(in: environment).contentInsets

        // Fit the tallest page and its padding between the controls, within the sheet's size limits.
        let height = ceil(insets.top + WelcomePageContentView.scrollingPadding * 2 + tallestPage + insets.bottom)
        return sheetLayout.size(width: width, fittingHeight: height)
    }

    /// Lays out the live controls in an environment, for both frame layout and sheet measurement.
    private func controlsLayout(in environment: WelcomeControlsLayout.Environment) -> WelcomeControlsLayout.Result {
        let measurements = WelcomeControlsLayout.Measurements(back: backButton, skip: skipButton,
                                                              primary: primaryButton, pageControl: pageControl)
        return WelcomeControlsLayout(environment: environment,
                                     maximumContentWidth: appearance.maximumContentWidth,
                                     measurements: measurements).makeLayout()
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

        // Lay out at the final size, show the current page, and start its media without announcing it.
        isVisible = true
        view.layoutIfNeeded()
        pagingScrollView.contentOffset = contentOffset(forPage: state.index)
        settleOnVisiblePage(announce: false)
    }

    /// Stops media and resolves an interrupted transition so the next appearance starts on a settled page.
    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        // Stop the active page's media while the flow is off screen.
        isVisible = false
        deactivateContent()

        // Resolve an interrupted transition before the next appearance. A swipe snaps to the nearest page.
        resolveTransition(otherwiseSettlingOn: nearestPageIndex())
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
        layoutControls()

        // A trait change has reached every page by now, so a deferred measurement sees the real text.
        if needsSheetSizeUpdate {
            needsSheetSizeUpdate = false
            updateSheetSize()
        }

        // Restore the page only once the viewport has a real size that differs from the last pass.
        let size = pagingScrollView.bounds.size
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
    /// - Parameter index: The page to commit unless Continue or Back has a destination of its own.
    private func resolveTransition(otherwiseSettlingOn index: Int) {
        // A Continue or Back destination takes precedence over the suggested page.
        let index = pageTransition.programmaticDestination ?? index

        // Stop an interrupted Continue or Back spring, but otherwise leave the scroll view's
        // animations alone: rotation lays out inside its own animation, and removing that would
        // snap the scroll view to its new size while the pages still slide into their new places.
        if pageTransition.programmaticDestination != nil {
            pagingScrollView.layer.removeAllAnimations()
        }

        // Commit the page, jump straight to it, and end the transition.
        state.move(to: index)
        pagingScrollView.contentOffset = contentOffset(forPage: state.index)
        stopTransition()
    }

    /// Refreshes the primary button's font when the user's Dynamic Type size changes.
    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        // A new Dynamic Type size rescales the primary button's title and changes the sheet's measured size.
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
    /// corners rather than the screen's safe area. The presenting controller's traits track
    /// folding and resizing independently of the sheet's own dimensions.
    private var isPresentedAsSheet: Bool {
        // System styles, such as `.fullScreen`, use UIKit's own presentation controllers.
        guard let presenting = presentingViewController,
              presentationController is WelcomeSheetPresentationController else {
            return false
        }
        return presenting.traitCollection.horizontalSizeClass != .compact
    }

    /// Rounds the shared background and clips its content while floating as a sheet, concentric
    /// with the inset buttons. Full-screen presentations fill the display without inset corners.
    /// - Parameter buttonHeight: The height of the navigation buttons in the sheet's corners.
    private func updateSheetCorners(buttonHeight: CGFloat) {
        // Round the background concentrically with the buttons as a sheet, or square it off when full screen.
        let radius = isPresentedAsSheet ? WelcomeControlsLayout.sheetCornerRadius(buttonHeight: buttonHeight) : 0
        presentationBackgroundView.layer.cornerRadius = radius

        // Clip the view to the same corners, touching its layer only when the radius changes.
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

    /// Applies the measured controls and keeps each page clear of the visible navigation buttons.
    private func layoutControls() {
        // Measure the controls for the current geometry, after restyling the buttons whose sizes depend on it.
        let environment = WelcomeControlsLayout.Environment(view: view, traits: traitCollection,
                                                            isSheet: isPresentedAsSheet)
        updateNavigationButtonSize()
        setSkipButtonShowsIcon(environment.verticalGutter != nil)
        let layout = controlsLayout(in: environment)

        // Round the sheet to match the buttons, then place Back, Skip, and the footer.
        let frames = layout.controls
        updateSheetCorners(buttonHeight: frames.back.height)
        backButton.frame = frames.back
        skipButton.frame = frames.skip
        footerView.frame = layout.background

        // Place the primary button in the footer's coordinates, noting whether its width changed.
        let footerOrigin = layout.background.origin
        let primaryWidthChanged = abs(primaryButton.bounds.width - frames.primary.width) > 0.5
        primaryButton.frame = frames.primary.offsetBy(dx: -footerOrigin.x, dy: -footerOrigin.y)

        // Resizing inside a rotation's animation does not always reach the button's own layout.
        // Lay its title out here so it stays centered throughout the same animation.
        if primaryWidthChanged {
            primaryButton.setNeedsLayout()
            primaryButton.layoutIfNeeded()
        }

        // Place the page indicator, sliding it toward Back's place when it shares a compact bar.
        pageIndicatorSlide = frames.progressWithoutBack.map { (withoutBack: $0, withBack: frames.progress) }
        pageControl.frame = frames.progress.offsetBy(dx: -footerOrigin.x, dy: -footerOrigin.y)
        updatePageIndicatorPosition()

        // Resize and reposition the pages for the current viewport.
        layoutPages()

        // Only an overflowing page may reclaim the navigation row, and it must still clear
        // whichever buttons are visible on that page. A side gutter has no buttons above it.
        let arrangement = pageArrangement
        for (index, content) in contentViews.enumerated() {
            content.navigationRow = layout.navigationRowTop.map { safeTop in
                var obstacles: [CGRect] = []
                if !layout.hasVerticalGutter {
                    if index > 0 { obstacles.append(frames.back) }
                    if index < contentViews.count - 1 { obstacles.append(frames.skip) }
                }
                return WelcomePageContentView.NavigationRow(safeTop: safeTop, obstacles: obstacles)
            }
            content.contentInsets = layout.contentInsets
            content.footerTop = layout.footerTop
            content.headerBottom = layout.headerBottom
            content.arrangement = arrangement
        }

        // The new insets may change whether content flows beneath the footer.
        updateFooterBackground()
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

        // Add every page once, then place the pager beneath the controls added after it.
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

        // Size every page to the viewport and place it in its reading-order slot.
        let size = pagingScrollView.bounds.size
        for (index, content) in contentViews.enumerated() {
            let frame = CGRect(origin: CGPoint(x: pageOriginX(forPage: index), y: 0), size: size)
            if content.frame != frame {
                content.frame = frame
            }
        }

        // Make the scrollable area exactly one viewport per page.
        let contentSize = CGSize(width: size.width * CGFloat(contentViews.count), height: size.height)
        if pagingScrollView.contentSize != contentSize {
            pagingScrollView.contentSize = contentSize
        }
    }

    /// Creates Back and Skip with the same appearance, so they can fade independently with the pages.
    private func configureNavigationButtons() {
        // The backward chevron mirrors automatically in right-to-left interfaces.
        let chevron = UIImage(systemName: "chevron.backward")

        // Use Liquid Glass where it's available, and a blurred capsule on earlier releases.
        var configuration: UIButton.Configuration
        if #available(iOS 26.0, *) {
            configuration = .glass()
        } else {
            // Earlier releases draw capsules over a blur because page content can scroll beneath them.
            configuration = .plain()
            configuration.cornerStyle = .capsule
            configuration.background.visualEffect = UIBlurEffect(style: .systemThinMaterial)
        }

        // Share one foreground color, button size, and symbol weight across both buttons.
        configuration.baseForegroundColor = .label
        configuration.buttonSize = .medium
        configuration.preferredSymbolConfigurationForImage =
            UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)

        // Like bar items, the titles don't grow with Dynamic Type. The Large Content
        // Viewer shows them enlarged when people with large text sizes press and hold.
        let font = UIFont.systemFont(ofSize: 19, weight: .regular)
        configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var result = attributes
            result.font = font
            return result
        }

        // Back shows only the chevron, and is padded out to a circle further below.
        var backConfiguration = configuration
        backConfiguration.image = chevron
        backConfiguration.contentInsets = .zero

        // Skip starts with its title, which it swaps for an icon in a vertical bar's gutter.
        var skipConfiguration = configuration
        skipConfiguration.title = strings.skip
        // A little more room around Skip's title than the system gives a capsule.
        skipConfiguration.contentInsets.leading += 4
        skipConfiguration.contentInsets.trailing += 4

        // Apply each button's style, accessibility, Large Content Viewer support, and action, then add it.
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

        // Apply the style and connect the button to advancing the flow.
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

        // Group the page indicator and primary button in the footer, above the pages.
        footerView.addSubview(pageControl)
        footerView.addSubview(primaryButton)
        presentationContentView.addSubview(footerView)

        // On short screens Back and Skip join the footer's bar, so keep them above its background.
        presentationContentView.bringSubviewToFront(backButton)
        presentationContentView.bringSubviewToFront(skipButton)

        // Apply the primary button's title font for the current Dynamic Type size.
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
        // Supply the scaled headline font through the configuration, so every button state keeps it.
        let headlineFont = UIFont.preferredFont(forTextStyle: .headline, compatibleWith: traitCollection)
        primaryButton.configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var result = attributes
            result.font = headlineFont
            return result
        }

        // Let the title wrap and stay centered at large sizes, then lay out for its new size.
        primaryButton.titleLabel?.adjustsFontForContentSizeCategory = true
        primaryButton.titleLabel?.numberOfLines = 0
        primaryButton.titleLabel?.textAlignment = .center
        view.setNeedsLayout()
    }

    /// Refreshes the controls from the flow state and the visible scroll position.
    private func updateControls() {
        // Fade Back and Skip to match the current scroll position.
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

        // Lay out again, since a new primary title may need a different height.
        view.setNeedsLayout()
    }

    // MARK: - Navigation Actions

    /// Fades Back in after the first page and Skip out before the last, following the pages'
    /// scroll position so both change in step with a swipe or an animated transition.
    private func updateNavigationButtonVisibility() {
        // Fade over the first and last page gaps, held back while the footer is still fading in.
        let position = pagePosition()
        let lastIndex = CGFloat(state.pages.count - 1)
        let entrance = footerEntranceVisibility
        setVisibility(min(max(position, 0), 1) * entrance, of: backButton)
        setVisibility(min(max(lastIndex - position, 0), 1) * entrance, of: skipButton)

        // Keep the page indicator in step with Back as it fades.
        updatePageIndicatorPosition()
    }

    /// Slides the page indicator between Back's place and its own as Back fades, following the
    /// pages' scroll position so it moves in step with a swipe or an animated transition.
    private func updatePageIndicatorPosition() {
        guard let slide = pageIndicatorSlide else { return }

        // Interpolate between the two positions, then convert from the view's coordinates to the footer's.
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
        } else if pageTransition.programmaticDestination == nil {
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
    @objc private func goBack() {
        navigate(to: (pageTransition.programmaticDestination ?? state.index) - 1)
    }

    /// Ends an unfinished flow without returning its pending answers.
    /// Skipping may interrupt a swipe before the final page settles.
    @objc private func skip() {
        finish(state.skip())
    }

    // MARK: - Page Transitions

    /// Starts a button-driven transition and activates the destination only after scrolling settles.
    /// - Parameter index: The destination's position in the configured page list.
    private func navigate(to index: Int) {
        guard !state.isFinished, state.pages.indices.contains(index),
              index != pageTransition.programmaticDestination else { return }

        // Continue or Back can redirect a transition already in motion, but a swipe in progress
        // belongs to the user's finger.
        if case .swiping = pageTransition { return }

        // Suspend media and swipes until the button transition has finished.
        deactivateContent()
        pageTransition = .programmatic(destination: index)
        pagingScrollView.isScrollEnabled = false
        updateControls()

        // Jump straight to the destination and settle when motion is reduced or the flow is off screen.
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
        UIView.animate(withDuration: Self.pageChangeDuration, delay: 0, usingSpringWithDamping: 1,
                       initialSpringVelocity: Self.pageChangeInitialVelocity,
                       options: [.allowUserInteraction, .beginFromCurrentState]) {
            self.pagingScrollView.contentOffset = destination
        } completion: { [weak self] finished in
            // An interrupted transition is resolved by whatever interrupted it.
            guard finished, let self, self.pageTransition.programmaticDestination == index else { return }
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
        pageTransition = .idle
        pagingScrollView.isScrollEnabled = !state.isFinished
        updateControls()
    }

    /// Commits the settled page, restores its answers, and optionally moves VoiceOver focus to its heading.
    /// - Parameter announce: Whether to announce the page after a user-initiated transition.
    private func settleOnVisiblePage(announce: Bool) {
        guard !state.isFinished else { return }

        // Button navigation has an explicit destination; swipes resolve to the nearest page.
        let index = pageTransition.programmaticDestination ?? nearestPageIndex()
        state.move(to: index)
        stopTransition()
        activateCurrentContent()

        // Move VoiceOver to the new page's heading after a user-initiated transition.
        if announce, isVisible {
            UIAccessibility.post(notification: .screenChanged, argument: activeContent?.headingAccessibilityElement)
        }
    }

    // MARK: - Page Content Lifecycle

    /// Activates only the settled, visible page and grants the first page its one-time entrance animation.
    private func activateCurrentContent() {
        guard isVisible, pageTransition == .idle, !state.isFinished,
              pagingScrollView.bounds.width > 0 else { return }

        // Only one page may be active at a time.
        let content = contentViews[state.index]
        if activeContent !== content {
            deactivateContent()
            activeContent = content
        }
        guard !content.isActive else { return }

        // Start the page's media, with the first page's entrance once, and fade the footer in as it ends.
        let entranceDuration = content.activate(animatingEntrance: state.consumeEntranceAnimation())
        revealFooter(endingWith: entranceDuration)
    }

    /// Stops the active page's media and any unfinished entrance animation.
    private func deactivateContent() {
        // Leaving the page before its entrance finishes shows the footer straight away.
        if activeContent != nil {
            finishFooterEntrance()
        }

        // Stop the page's media and entrance, and leave no page active.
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

        // Mark the entrance finished once the fade completes.
        animator.addCompletion { [weak self] _ in
            self?.footerEntranceAnimator = nil
            self?.isFooterAwaitingEntrance = false
        }

        // Retain the animator so a page change can interrupt it, then start the fade.
        footerEntranceAnimator = animator
        animator.startAnimation()
    }

    /// Ends any footer fade and shows the footer at full opacity.
    private func finishFooterEntrance() {
        guard isFooterAwaitingEntrance else { return }

        // Cancel a fade that is still waiting to begin.
        footerEntranceTask?.cancel()
        footerEntranceTask = nil

        // Stop a fade in progress without running its completion.
        if let animator = footerEntranceAnimator, animator.state == .active {
            animator.stopAnimation(true)
        }
        footerEntranceAnimator = nil

        // End the entrance with the footer fully shown.
        isFooterAwaitingEntrance = false
        setFooterAlpha(1)
    }

    /// Sets the opacity of the page indicator and primary button together.
    /// - Parameter alpha: The footer's opacity.
    private func setFooterAlpha(_ alpha: CGFloat) {
        // Fade the footer's controls and background together, recording the level for Back and Skip.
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

        // Find the two pages on screen and how far the pages are between them.
        let lastIndex = contentViews.count - 1
        let position = min(max(pagePosition(), 0), CGFloat(lastIndex))
        let lower = Int(position.rounded(.down))
        let upper = min(lower + 1, lastIndex)
        let progress = position - CGFloat(lower)

        // Each page's own visibility, so a page with a lot of overflow can't dominate the blend.
        func visibility(of content: WelcomePageContentView) -> CGFloat {
            min(max(content.contentDepthBeneathControls / 16, 0), 1)
        }

        // Show the background once the blend passes halfway, keeping it hidden while the footer is.
        let blended = visibility(of: contentViews[lower]) * (1 - progress)
            + visibility(of: contentViews[upper]) * progress
        footerView.setShowsBackground(blended * footerEntranceVisibility > 0.5, animated: isVisible)
    }

    // MARK: - Flow Completion

    /// Freezes interaction before handing a terminal outcome to the host.
    /// - Parameter outcome: The state object's result, or `nil` if the action was not accepted.
    private func finish(_ outcome: WelcomeOutcome?) {
        guard let outcome else { return }

        // Stop the page's media and any transition still in progress.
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

        // Stop the active page's media while the user swipes.
        deactivateContent()

        // A new drag may catch a decelerating swipe; its old destination no longer applies.
        pageTransition = .swiping(destination: nil)
        updateControls()
    }

    /// Fades Back and Skip and moves the page indicator with the scroll position, so they follow a
    /// swipe or animated transition live. The flow's current page still changes only on settling.
    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === pagingScrollView, !state.isFinished else { return }

        // Fade Back and Skip, and blend the footer's background, with the scroll position.
        updateNavigationButtonVisibility()
        updateFooterBackground()

        // Move the indicator's current dot as soon as a different page is nearest the center.
        let index = nearestPageIndex()
        if index != pageControl.currentPage {
            pageControl.currentPage = index
        }
    }

    /// Notes where a swipe will land as soon as the user lets go, so the primary button's title
    /// changes while the page decelerates into place.
    public func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint,
                                          targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        guard scrollView === pagingScrollView, case .swiping = pageTransition, !state.isFinished else { return }
        pageTransition = .swiping(destination: nearestPageIndex(atContentOffsetX: targetContentOffset.pointee.x))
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
        if scrollView === pagingScrollView, pageTransition.programmaticDestination == nil {
            settleOnVisiblePage(announce: true)
        }
    }
}
