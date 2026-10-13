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

/// Presents configured pages and returns a single outcome. The host owns dismissal
/// and persistence. Create a new controller for each new onboarding flow.
@MainActor
public final class WelcomeViewController: UIViewController {

    // MARK: - Public Properties

    /// The stable identifier of the current page. Updated when a page transition settles.
    public var currentPageID: String {
        state.pages[state.index].id
    }

    // MARK: - Private Properties

    /// The page definitions, current position, and pending answers for this flow.
    private let state: WelcomeFlowState

    /// The colors, base fonts, and content width supplied by the host.
    private let appearance: WelcomeAppearance

    /// The host's localized navigation and completion button titles.
    private let strings: WelcomeStrings

    /// Called once when the user completes or skips the flow. The host handles dismissal.
    private let onFinish: (WelcomeOutcome) -> Void

    /// A horizontal layout that follows the interface's reading direction.
    private let layout = WelcomePagingLayout()

    /// The horizontally paged container. Each cell owns a vertically scrollable page.
    private lazy var collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)

    /// Returns to the preceding page. Hidden on the first page.
    private let backButton = WelcomeNavigationButton(type: .system)

    /// Ends the flow without returning pending answers. Hidden on the last page.
    private let skipButton = WelcomeNavigationButton(type: .system)

    /// Advances to the next page, or completes the flow on the last page.
    private let primaryButton = UIButton(type: .system)

    /// Displays the current position without accepting navigation gestures.
    private let pageControl = UIPageControl()

    /// The settled page whose content lifecycle is active.
    private weak var activeContent: WelcomePageContentView?

    /// Whether the controller is on screen and may activate page media.
    private var isVisible = false

    /// Prevents button actions while a swipe or an animated button transition is in progress.
    private var isTransitioning = false

    /// The destination of a button transition, retained if resizing or dismissal interrupts it.
    private var programmaticTarget: Int?

    /// The last page size, used to detect rotation and changes to the available window size.
    private var previousViewportSize: CGSize = .zero

    // MARK: - View Creation

    /// Creates a new onboarding flow with independent navigation and pending answers.
    /// - Parameters:
    ///   - pages: The pages to display, in order. Page IDs must be nonempty and unique;
    ///     option IDs must be nonempty and unique within their page.
    ///   - appearance: The colors, base fonts, and content width. Uses the default appearance when `nil`.
    ///   - strings: The navigation button titles. Defaults to WelcomeKit's bundled localized copy.
    ///   - onFinish: Called on the main actor once the user completes or skips the flow.
    ///     The host is responsible for dismissal, persistence, and any work requested by the answers.
    /// - Throws: A `WelcomeConfigurationError` if the page list or its identifiers are invalid.
    public init(pages: [WelcomePage], appearance: WelcomeAppearance? = nil,
                strings: WelcomeStrings = WelcomeStrings(),
                onFinish: @escaping (WelcomeOutcome) -> Void) throws {
        // Validate page identity and capture each option's initial value before creating the UI.
        state = try WelcomeFlowState(pages: pages)
        self.appearance = appearance ?? WelcomeAppearance()
        self.strings = strings
        self.onFinish = onFinish
        super.init(nibName: nil, bundle: nil)

        // Exiting a modal interactively would otherwise bypass the outcome contract.
        isModalInPresentation = true
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(pages:appearance:strings:onFinish:).")
    }

    // MARK: - View Lifecycle

    /// Builds the page container and the fixed navigation controls.
    public override func viewDidLoad() {
        super.viewDidLoad()

        // Apply the host's appearance before configuring child views.
        view.backgroundColor = appearance.backgroundColor
        view.tintColor = appearance.tintColor

        configureCollectionView()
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

    /// Refreshes navigation fonts when the user's Dynamic Type size changes.
    public override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            configureButtonFonts()
        }

        view.setNeedsLayout()
    }

    /// Positions the fixed controls inside the safe area and gives the remaining height to paging.
    private func layoutControls() {
        let safeBounds = view.bounds.inset(by: view.safeAreaInsets)
        let maximumWidth = max(200, appearance.maximumContentWidth)
        let controlWidth = min(maximumWidth, max(0, safeBounds.width - 48))
        let controlX = safeBounds.midX - controlWidth / 2
        let isRightToLeft = view.effectiveUserInterfaceLayoutDirection == .rightToLeft

        // Measure the navigation titles before assigning their shared row height.
        // Give a short title its natural width so a longer translation can use the remaining space.
        var backWidth = backButton.isHidden ? 0 : backButton.sizeThatFits(
            CGSize(width: controlWidth, height: .greatestFiniteMagnitude)).width
        var skipWidth = skipButton.isHidden ? 0 : skipButton.sizeThatFits(
            CGSize(width: controlWidth, height: .greatestFiniteMagnitude)).width
        if !backButton.isHidden, !skipButton.isHidden {
            let availableWidth = max(0, controlWidth - 12)
            if backWidth + skipWidth > availableWidth {
                let halfWidth = availableWidth / 2
                backWidth = min(backWidth, max(halfWidth, availableWidth - skipWidth))
                skipWidth = min(skipWidth, availableWidth - backWidth)
            }
        }

        let backSize = backButton.sizeThatFits(CGSize(width: backWidth, height: .greatestFiniteMagnitude))
        let skipSize = skipButton.sizeThatFits(CGSize(width: skipWidth, height: .greatestFiniteMagnitude))
        let navigationHeight = max(44, max(backButton.isHidden ? 0 : backSize.height,
                                           skipButton.isHidden ? 0 : skipSize.height))
        let navigationY = safeBounds.minY + 4
        backButton.frame = CGRect(x: isRightToLeft ? controlX + controlWidth - backWidth : controlX,
                                  y: navigationY, width: backWidth, height: navigationHeight)
        skipButton.frame = CGRect(x: isRightToLeft ? controlX : controlX + controlWidth - skipWidth,
                                  y: navigationY, width: skipWidth, height: navigationHeight)

        // The primary button grows vertically with its title, keeping the full translation visible.
        let primaryHeight = primaryButtonHeight(for: controlWidth)
        primaryButton.frame = CGRect(x: controlX, y: safeBounds.maxY - 12 - primaryHeight,
                                     width: controlWidth, height: primaryHeight)
        let progressHeight = ceil(pageControl.sizeThatFits(
            CGSize(width: controlWidth, height: .greatestFiniteMagnitude)).height)
        pageControl.frame = CGRect(x: controlX, y: primaryButton.frame.minY - 12 - progressHeight,
                                   width: controlWidth, height: progressHeight)

        let contentY = navigationY + navigationHeight + 8
        collectionView.frame = CGRect(x: safeBounds.minX, y: contentY, width: max(0, safeBounds.width),
                                      height: max(0, pageControl.frame.minY - 8 - contentY))
    }

    /// Measures the configured title at the button's available text width, including its content padding.
    private func primaryButtonHeight(for width: CGFloat) -> CGFloat {
        let title = state.isLastPage ? strings.getStarted : strings.continue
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

    /// Creates the top navigation and the footer containing page progress and the primary action.
    private func configureControls() {
        // Place Back and Skip above the page's scrollable content.
        backButton.setTitle(strings.back, for: .normal)
        backButton.setImage(UIImage(systemName: "chevron.backward"), for: .normal)
        backButton.tintColor = appearance.bodyColor
        backButton.setTitleColor(appearance.bodyColor, for: .normal)
        backButton.accessibilityIdentifier = "welcome.back"
        backButton.addTarget(self, action: #selector(goBack), for: .touchUpInside)

        skipButton.setTitle(strings.skip, for: .normal)
        skipButton.setTitleColor(appearance.bodyColor, for: .normal)
        skipButton.accessibilityIdentifier = "welcome.skip"
        skipButton.addTarget(self, action: #selector(skip), for: .touchUpInside)

        // Use a filled capsule for Continue and Get Started, with space for larger text.
        var configuration = UIButton.Configuration.filled()
        configuration.baseBackgroundColor = appearance.tintColor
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
        pageControl.currentPageIndicatorTintColor = appearance.tintColor
        pageControl.pageIndicatorTintColor = appearance.captionColor.withAlphaComponent(0.35)
        pageControl.isUserInteractionEnabled = false
        pageControl.accessibilityTraits = .staticText
        pageControl.accessibilityIdentifier = "welcome.progress"

        view.addSubview(backButton)
        view.addSubview(skipButton)
        view.addSubview(pageControl)
        view.addSubview(primaryButton)

        configureButtonFonts()
    }

    /// Applies Dynamic Type fonts to both standard and configuration-based buttons.
    private func configureButtonFonts() {
        let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traitCollection)
        backButton.titleLabel?.font = font
        backButton.titleLabel?.adjustsFontForContentSizeCategory = true
        backButton.titleLabel?.numberOfLines = 0
        backButton.titleLabel?.lineBreakMode = .byWordWrapping
        skipButton.titleLabel?.font = font
        skipButton.titleLabel?.adjustsFontForContentSizeCategory = true
        skipButton.titleLabel?.numberOfLines = 0
        skipButton.titleLabel?.lineBreakMode = .byWordWrapping

        // UIButton.Configuration owns the primary title's attributes across state changes.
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

    /// Keeps navigation titles, visibility, and enabled state in sync with the settled flow state.
    private func updateControls() {
        backButton.isHidden = state.index == 0
        skipButton.isHidden = state.isLastPage
        primaryButton.configuration?.title = state.isLastPage ? strings.getStarted : strings.continue
        pageControl.currentPage = state.index

        // Ignore repeated actions during a transition and after a terminal outcome.
        let enabled = !state.isFinished && !isTransitioning
        backButton.isEnabled = enabled
        skipButton.isEnabled = enabled
        primaryButton.isEnabled = enabled
        view.setNeedsLayout()
    }

    // MARK: - Navigation Actions

    /// Returns to the preceding page without discarding its pending answers.
    @objc private func goBack() {
        navigate(to: state.index - 1)
    }

    /// Advances one page, or returns the final answers when Get Started is tapped.
    @objc private func advance() {
        guard !isTransitioning, !state.isFinished else { return }

        if state.isLastPage {
            finish(state.complete())
        } else {
            navigate(to: state.index + 1)
        }
    }

    /// Ends an unfinished flow without returning its pending answers.
    @objc private func skip() {
        guard !isTransitioning else { return }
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

    /// Activates only the settled, visible page and consumes its one-time welcome animation.
    private func activateCurrentContent() {
        guard isVisible, !isTransitioning, !state.isFinished,
              let cell = collectionView.cellForItem(at: IndexPath(item: state.index, section: 0)) as? WelcomeHostingCell,
              let content = cell.pageContent else { return }
        guard activeContent !== content else { return }

        // Cell reuse must never reset selections or activate two media views at once.
        deactivateContent()
        activeContent = content
        content.updateSelections(state.selections[currentPageID] ?? [:])
        content.activate(animateWelcome: state.consumeWelcomeAnimation())
    }

    /// Stops the active page's media and any unfinished entrance animation.
    private func deactivateContent() {
        activeContent?.deactivate()
        activeContent = nil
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
        onFinish(outcome)
    }
}

// MARK: - Collection View Data Source & Delegate

extension WelcomeViewController: UICollectionViewDataSource, UICollectionViewDelegate {

    /// Provides one horizontally paged cell for each configured page.
    public func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        state.pages.count
    }

    /// Creates page content using the flow's pending answers, rather than resetting to its initial choices.
    public func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: "page", for: indexPath) as! WelcomeHostingCell
        let page = state.pages[indexPath.item]

        // Keep answers in the flow state so they survive cell reuse and backward navigation.
        cell.host(WelcomePageContentView(page: page, appearance: appearance,
                                        selections: state.selections[page.id] ?? [:]) { [weak self] optionID, selected in
            self?.state.setSelection(selected, pageID: page.id, optionID: optionID)
        })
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
        (cell as? WelcomeHostingCell)?.pageContent?.deactivate()
    }

    // MARK: - Scroll View Delegate

    /// Suspends media and button navigation while the user is paging horizontally.
    public func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        guard scrollView === collectionView, !state.isFinished else { return }

        deactivateContent()
        isTransitioning = true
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

// MARK: - Navigation Button

/// Measures wrapped navigation titles and positions the optional icon on the leading edge.
private final class WelcomeNavigationButton: UIButton {

    /// Returns the space needed for the title and icon while keeping a minimum 44-point tap target.
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        guard size.width > 0 else { return .zero }

        let imageSize = currentImage?.size ?? .zero
        let imageSpacing: CGFloat = imageSize.width > 0 ? 4 : 0
        let titleWidth = max(1, size.width - imageSize.width - imageSpacing)
        let titleSize = titleLabel?.sizeThatFits(
            CGSize(width: titleWidth, height: .greatestFiniteMagnitude)) ?? .zero
        return CGSize(width: min(size.width, max(44, ceil(imageSize.width + imageSpacing + titleSize.width))),
                      height: max(44, ceil(max(imageSize.height, titleSize.height))))
    }

    /// Centers the measured content inside the tap target without relying on UIButton's single-line sizing.
    override func layoutSubviews() {
        super.layoutSubviews()

        let imageSize = currentImage?.size ?? .zero
        let imageSpacing: CGFloat = imageSize.width > 0 ? 4 : 0
        let availableWidth = max(0, bounds.width - imageSize.width - imageSpacing)
        let measuredTitle = titleLabel?.sizeThatFits(
            CGSize(width: max(1, availableWidth), height: .greatestFiniteMagnitude)) ?? .zero
        let titleSize = CGSize(width: min(availableWidth, ceil(measuredTitle.width)),
                               height: ceil(measuredTitle.height))
        let contentWidth = imageSize.width + imageSpacing + titleSize.width
        let contentX = bounds.midX - contentWidth / 2
        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft

        imageView?.frame = CGRect(x: isRightToLeft ? contentX + titleSize.width + imageSpacing : contentX,
                                  y: bounds.midY - imageSize.height / 2,
                                  width: imageSize.width, height: imageSize.height)
        titleLabel?.frame = CGRect(x: isRightToLeft ? contentX : contentX + imageSize.width + imageSpacing,
                                   y: bounds.midY - titleSize.height / 2,
                                   width: titleSize.width, height: titleSize.height)
    }
}

// MARK: - Paging Layout

/// Preserves the configured page order while following the interface's reading direction.
private final class WelcomePagingLayout: UICollectionViewFlowLayout {

    /// Allows the first page to begin on the right in right-to-left layouts.
    override var flipsHorizontallyInOppositeLayoutDirection: Bool {
        true
    }
}

// MARK: - Page Hosting Cell

/// Owns the content view for a displayed page and tears down its media before reuse.
private final class WelcomeHostingCell: UICollectionViewCell {

    /// The page content currently installed in this cell.
    private(set) var pageContent: WelcomePageContentView?

    /// Replaces the previous page content and fills the cell with the new content.
    /// - Parameter content: A fresh content view configured with the flow's current answers.
    func host(_ content: WelcomePageContentView) {
        // Media must stop before its content view leaves the hierarchy.
        pageContent?.deactivate()
        pageContent?.removeFromSuperview()
        pageContent = content

        contentView.addSubview(content)
        content.frame = contentView.bounds
        setNeedsLayout()
    }

    /// Resizes the hosted page whenever the collection view changes the cell's viewport.
    override func layoutSubviews() {
        super.layoutSubviews()

        pageContent?.frame = contentView.bounds
    }

    /// Removes the previous page so reused cells cannot retain active media or stale answers.
    override func prepareForReuse() {
        super.prepareForReuse()

        pageContent?.deactivate()
        pageContent?.removeFromSuperview()
        pageContent = nil
    }
}
