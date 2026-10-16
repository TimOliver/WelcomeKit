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

    /// A horizontal layout that follows the interface's reading direction.
    private let layout = WelcomePagingLayout()

    /// The horizontally paged container. Each cell owns a vertically scrollable page.
    private lazy var collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)

    /// Returns to the previous page. Hidden on the first page, and fades with the pages' scroll position.
    private let backButton = UIButton(type: .system)

    /// Ends the flow early. Hidden on the final page, and fades with the pages' scroll position.
    private let skipButton = UIButton(type: .system)

    /// The bottom of the row containing Back and Skip, which page content stays clear of.
    private var navigationRowMaxY: CGFloat = 0

    /// One content view per page for the life of the flow. Cells display these rather than
    /// rebuilding them, so media is created once and option rows keep their own state.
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
        view.backgroundColor = appearance.backgroundColor
        if let tintColor = appearance.tintColor {
            view.tintColor = tintColor
        }

        configureCollectionView()
        configureNavigationButtons()
        configureControls()
        updateControls()
    }

    /// Restores the current page and activates its media once the controller is visible.
    public override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        isVisible = true
        collectionView.layoutIfNeeded()
        collectionView.scrollToItem(at: IndexPath(item: state.index, section: 0),
                                    at: .centeredHorizontally, animated: false)
        settleOnVisiblePage(announce: false)
    }

    /// Stops media and resolves an interrupted transition so the next appearance starts on a settled page.
    public override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)

        isVisible = false
        deactivateContent()

        // Resolve an interrupted button transition before the next appearance.
        let center = CGPoint(x: collectionView.bounds.midX, y: collectionView.bounds.midY)
        let target = programmaticTarget ?? collectionView.indexPathForItem(at: center)?.item ?? state.index

        // Cancel scrolling before clearing its destination in stopTransition().
        collectionView.setContentOffset(collectionView.contentOffset, animated: false)
        state.move(to: target)
        collectionView.scrollToItem(at: IndexPath(item: state.index, section: 0),
                                    at: .centeredHorizontally, animated: false)
        stopTransition()
    }

    // MARK: - View Sizing & Layout

    /// Positions the controls and resizes each page while preserving the current or requested page's identity.
    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

        layoutControls()

        let size = collectionView.bounds.size
        guard size.width > 0, size.height > 0, size != previousViewportSize else { return }
        previousViewportSize = size

        // Preserve identity across rotation and split-view resizing, including an
        // interrupted animated transition. Do not derive the new index from an old offset.
        let index = programmaticTarget ?? state.index
        deactivateContent()
        collectionView.setContentOffset(collectionView.contentOffset, animated: false)

        // Complete the new layout before scrolling to the preserved page.
        layout.itemSize = size
        layout.invalidateLayout()
        collectionView.layoutIfNeeded()
        state.move(to: index)
        collectionView.scrollToItem(at: IndexPath(item: index, section: 0),
                                    at: .centeredHorizontally, animated: false)

        stopTransition()
        activateCurrentContent()
    }

    /// Refreshes the primary button's font when the user's Dynamic Type size changes.
    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            configurePrimaryButtonFont()
        }

        view.setNeedsLayout()
    }

    /// Positions the fixed controls inside the safe area and insets each page's content clear of them.
    private func layoutControls() {
        let safeBounds = view.bounds.inset(by: view.safeAreaInsets)
        let maximumWidth = max(200, appearance.maximumContentWidth)
        let controlWidth = min(maximumWidth, max(0, safeBounds.width - 48))
        let controlX = safeBounds.midX - controlWidth / 2

        // Back leads and Skip trails in a row at the top of the safe area, inset like bar items.
        let backSize = navigationButtonSize(backButton)
        let skipSize = navigationButtonSize(skipButton)
        let rowHeight = max(44, backSize.height, skipSize.height)
        let isRightToLeft = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
        let leadingX = safeBounds.minX + 16
        let trailingX = safeBounds.maxX - 16
        backButton.frame = CGRect(x: isRightToLeft ? trailingX - backSize.width : leadingX,
                                  y: safeBounds.minY + (rowHeight - backSize.height) / 2,
                                  width: backSize.width, height: backSize.height)
        skipButton.frame = CGRect(x: isRightToLeft ? leadingX : trailingX - skipSize.width,
                                  y: safeBounds.minY + (rowHeight - skipSize.height) / 2,
                                  width: skipSize.width, height: skipSize.height)
        navigationRowMaxY = safeBounds.minY + rowHeight

        // The primary button grows vertically with its title, keeping the full translation visible.
        let primaryHeight = primaryButtonHeight(for: controlWidth)
        let primaryFrame = CGRect(x: controlX, y: safeBounds.maxY - 12 - primaryHeight,
                                  width: controlWidth, height: primaryHeight)
        let progressHeight = ceil(pageControl.sizeThatFits(
            CGSize(width: controlWidth, height: .greatestFiniteMagnitude)).height)
        let progressFrame = CGRect(x: controlX, y: primaryFrame.minY - 12 - progressHeight,
                                   width: controlWidth, height: progressHeight)

        // The footer spans the full width from just above the page indicator to the bottom of the screen.
        let footerTop = progressFrame.minY - 12
        footerView.frame = CGRect(x: 0, y: footerTop, width: view.bounds.width,
                                  height: max(0, view.bounds.maxY - footerTop))
        let footerOrigin = footerView.frame.origin
        primaryButton.frame = primaryFrame.offsetBy(dx: -footerOrigin.x, dy: -footerOrigin.y)
        pageControl.frame = progressFrame.offsetBy(dx: -footerOrigin.x, dy: -footerOrigin.y)

        // The collection view fills the whole region so content flows all the other content
        collectionView.frame = view.bounds

        // Each page scrolls beneath the navigation row and footer, but keeps its content clear of them.
        let insets = UIEdgeInsets(top: navigationRowMaxY + 8,
                                  left: safeBounds.minX,
                                  bottom: max(0, view.bounds.maxY - progressFrame.minY + 8),
                                  right: max(0, view.bounds.maxX - safeBounds.maxX))
        for content in contentViews {
            content.contentInsets = insets
        }
        updateFooterBackground()
    }

    /// Measures a navigation button at its natural size, with at least a 44-point touch target.
    /// - Parameter button: Back or Skip.
    /// - Returns: The button's size.
    private func navigationButtonSize(_ button: UIButton) -> CGSize {
        let size = button.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: 44))
        return CGSize(width: max(44, ceil(size.width)), height: max(44, ceil(size.height)))
    }

    /// Measures the configured title at the button's available text width, including its content padding.
    private func primaryButtonHeight(for width: CGFloat) -> CGFloat {
        let title = primaryTitle
        let font = UIFont.preferredFont(forTextStyle: .headline, compatibleWith: traitCollection)
        let textBounds = (title as NSString).boundingRect(
            with: CGSize(width: max(1, width - 48), height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            attributes: [.font: font], context: nil)
        return max(54, ceil(textBounds.height) + 34)
    }

    // MARK: - View Configuration

    /// Configures edge-to-edge horizontal paging between the fixed navigation and footer.
    private func configureCollectionView() {
        layout.scrollDirection = .horizontal
        layout.minimumLineSpacing = 0
        layout.minimumInteritemSpacing = 0

        // Each item fills the viewport; vertical scrolling belongs to the page's content view.
        collectionView.backgroundColor = .clear
        collectionView.isPagingEnabled = true
        collectionView.showsHorizontalScrollIndicator = false
        collectionView.contentInsetAdjustmentBehavior = .never
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.register(WelcomeHostingCell.self, forCellWithReuseIdentifier: "page")
        collectionView.accessibilityIdentifier = "welcome.pages"
        view.addSubview(collectionView)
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
            // Borderless controls inherit the accent, with the localized title beside the chevron.
            backConfiguration = .plain()
            skipConfiguration = .plain()
            backConfiguration.title = strings.back
            backConfiguration.imagePadding = 4
        }
        backConfiguration.image = chevron
        backConfiguration.preferredSymbolConfigurationForImage =
            UIImage.SymbolConfiguration(pointSize: 17, weight: .semibold)
        skipConfiguration.title = strings.skip

        // Like bar items, the titles don't grow with Dynamic Type. The Large Content
        // Viewer shows them enlarged when people with large text sizes press and hold.
        let font = UIFont.systemFont(ofSize: 17)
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
            view.addSubview(button)
        }
        backButton.largeContentImage = chevron
    }

    /// Creates the footer containing page progress and the primary action.
    private func configureControls() {
        // Use a filled capsule for Continue and Get Started, with space for larger text.
        var configuration = UIButton.Configuration.filled()
        // An unset background color lets UIKit use the button's inherited tint.
        configuration.baseForegroundColor = appearance.buttonTextColor
        configuration.cornerStyle = .capsule
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 17, leading: 24, bottom: 17, trailing: 24)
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
        view.addSubview(footerView)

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

    /// Keeps button titles, visibility, and enabled state in sync with the settled flow state.
    private func updateControls() {
        updateNavigationButtonVisibility()
        // The title follows a transition's destination, so it changes when a swipe is released or a
        // button is tapped, rather than when the page lands.
        primaryButton.configuration?.title = primaryTitle
        pageControl.currentPage = state.index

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
        setVisibility(min(max(position, 0), 1), of: backButton)
        setVisibility(min(max(lastIndex - position, 0), 1), of: skipButton)
    }

    /// Sets a navigation button's opacity, removing it from hit testing and VoiceOver once it's invisible.
    /// - Parameters:
    ///   - alpha: The button's opacity.
    ///   - button: Back or Skip.
    private func setVisibility(_ alpha: CGFloat, of button: UIButton) {
        button.alpha = alpha
        button.isHidden = alpha < 0.01
    }

    /// The page at the center of the viewport, including how far it is through a transition.
    /// - Returns: A fractional index in the configured page order, or the settled page before layout.
    private func pagePosition() -> CGFloat {
        guard collectionView.bounds.width > 0,
              let first = layout.layoutAttributesForItem(at: IndexPath(item: 0, section: 0))?.frame,
              first.width > 0 else { return CGFloat(state.index) }

        // Measure from the first page's actual frame, which sits at the far end when the
        // layout flips for right-to-left interfaces. The step's sign carries the direction.
        var step = first.width
        if state.pages.count > 1,
           let second = layout.layoutAttributesForItem(at: IndexPath(item: 1, section: 0))?.frame {
            step = second.minX - first.minX
        }
        guard step != 0 else { return CGFloat(state.index) }
        return (collectionView.contentOffset.x - first.minX) / step
    }

    /// Advances one page, or returns the final answers when Get Started is tapped.

    @objc private func advance() {
        // A page change already in flight takes priority, so a quick second tap can't skip a page.
        guard !isTransitioning, !state.isFinished else { return }

        if state.isLastPage {
            finish(state.complete())
        } else {
            navigate(to: state.index + 1)
        }
    }

    /// Returns to the previous page. Like Continue, a tap during a page change is ignored.
    @objc private func goBack() {
        navigate(to: state.index - 1)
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
        guard !isTransitioning, !state.isFinished, state.pages.indices.contains(index) else { return }

        // Suspend media and further navigation until this transition has finished.
        deactivateContent()
        programmaticTarget = index
        isTransitioning = true
        collectionView.isScrollEnabled = false
        updateControls()

        // A transition without animation does not receive UIKit's scrolling-animation callback.
        let animated = !UIAccessibility.isReduceMotionEnabled && isVisible
        collectionView.scrollToItem(at: IndexPath(item: index, section: 0),
                                    at: .centeredHorizontally, animated: animated)
        if !animated {
            settleOnVisiblePage(announce: true)
        }
    }

    /// Clears a transition's destination and restores navigation if the flow is still unfinished.
    private func stopTransition() {
        programmaticTarget = nil
        swipeTarget = nil
        isTransitioning = false
        collectionView.isScrollEnabled = !state.isFinished
        updateControls()
    }

    /// Commits the settled page, restores its answers, and optionally moves VoiceOver focus to its heading.
    /// - Parameter announce: Whether to announce the page after a user-initiated transition.
    private func settleOnVisiblePage(announce: Bool) {
        guard !state.isFinished else { return }

        // Button navigation has an explicit destination; swipes resolve to the viewport's center.
        let center = CGPoint(x: collectionView.bounds.midX, y: collectionView.bounds.midY)
        let index = programmaticTarget ?? collectionView.indexPathForItem(at: center)?.item ?? state.index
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
        guard isVisible, !isTransitioning, !state.isFinished,
              let cell = collectionView.cellForItem(at: IndexPath(item: state.index, section: 0)) as? WelcomeHostingCell,
              let content = cell.pageContent else { return }

        // Only one page may be active at a time. A reloaded cell hosts the same content view
        // again, which a cell leaving the viewport may already have deactivated.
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

            let animator = UIViewPropertyAnimator(duration: fadeDuration, curve: .easeInOut) { [weak self] in
                self?.setFooterAlpha(1)
            }
            animator.addCompletion { [weak self] _ in
                self?.footerEntranceAnimator = nil
                self?.isFooterAwaitingEntrance = false
            }
            self.footerEntranceAnimator = animator
            animator.startAnimation()
        }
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
    }

    /// Shows the footer's background only while page content flows beneath it. Mid-swipe, it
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
            min(max(content.contentDepthBeneathFooter / 16, 0), 1)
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
        collectionView.isUserInteractionEnabled = false
        delegate?.welcomeViewController(self, didFinishWith: outcome)
    }
}

// MARK: - Collection View Data Source & Delegate

extension WelcomeViewController: UICollectionViewDataSource, UICollectionViewDelegate {

    /// Provides one horizontally paged cell for each configured page.
    public func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        state.pages.count
    }

    /// Displays the page's long-lived content view, so cell reuse never rebuilds media or option rows.
    public func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "page", for: indexPath) as! WelcomeHostingCell
        cell.host(contentViews[indexPath.item])
        return cell
    }

    /// Defers activation until UIKit has made the cell available at its index path.
    public func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell,
                               forItemAt indexPath: IndexPath) {
        // willDisplay may be called before the cell becomes retrievable by index path.
        // A queued check distinguishes settled activation from partial visibility.
        DispatchQueue.main.async { [weak self] in
            self?.activateCurrentContent()
        }
    }

    /// Stops media in a cell that has left the viewport, including during a swipe.
    public func collectionView(_ collectionView: UICollectionView, didEndDisplaying cell: UICollectionViewCell,
                               forItemAt indexPath: IndexPath) {
        guard let content = (cell as? WelcomeHostingCell)?.pageContent else { return }

        // Clear the active reference too, so a reloaded cell can reactivate the same content view.
        if content === activeContent {
            deactivateContent()
        } else {
            content.deactivate()
        }
    }

    // MARK: - Scroll View Delegate

    /// Suspends media and button navigation while the user is paging horizontally.
    public func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        guard scrollView === collectionView, !state.isFinished else { return }

        deactivateContent()
        isTransitioning = true
        updateControls()
    }

    /// Fades Back and Skip and moves the page indicator with the scroll position, so they follow a
    /// swipe or animated transition live. The flow's current page still changes only on settling.
    public func scrollViewDidScroll(_ scrollView: UIScrollView) {
        guard scrollView === collectionView, !state.isFinished else { return }
        updateNavigationButtonVisibility()
        updateFooterBackground()

        // Between two cells there is no item at the center, so keep the current indicator.
        let center = CGPoint(x: collectionView.bounds.midX, y: collectionView.bounds.midY)
        guard let index = collectionView.indexPathForItem(at: center)?.item,
              index != pageControl.currentPage else { return }
        pageControl.currentPage = index
    }

    /// Notes where a swipe will land as soon as the user lets go, so the primary button's title
    /// changes while the page decelerates into place.
    public func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint,
                                          targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        guard scrollView === collectionView, isTransitioning, !state.isFinished else { return }

        // Look up the destination by position, which also handles right-to-left layouts.
        let target = CGPoint(x: targetContentOffset.pointee.x + collectionView.bounds.width / 2,
                             y: collectionView.bounds.midY)
        guard let index = collectionView.indexPathForItem(at: target)?.item else { return }
        swipeTarget = index
        updateControls()
    }

    /// Settles a swipe immediately when it ends without deceleration.
    public func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if scrollView === collectionView, !decelerate {
            settleOnVisiblePage(announce: true)
        }
    }

    /// Settles a swipe after its remaining momentum has stopped.
    public func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        if scrollView === collectionView {
            settleOnVisiblePage(announce: true)
        }
    }

    /// Settles an animated transition initiated by Back or Continue.
    public func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        if scrollView === collectionView {
            settleOnVisiblePage(announce: true)
        }
    }
}
