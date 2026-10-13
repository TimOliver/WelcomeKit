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
    private let backButton = UIButton(type: .system)

    /// Ends the flow without returning pending answers. Hidden on the last page.
    private let skipButton = UIButton(type: .system)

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

    /// Resizes each page to the viewport while preserving the current or requested page's identity.
    public override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()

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
        collectionView.translatesAutoresizingMaskIntoConstraints = false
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

        let spacer = UIView()
        let navigation = UIStackView(arrangedSubviews: [backButton, spacer, skipButton])
        navigation.axis = .horizontal
        navigation.spacing = 12
        navigation.alignment = .fill
        navigation.translatesAutoresizingMaskIntoConstraints = false
        backButton.setContentHuggingPriority(.required, for: .horizontal)
        skipButton.setContentHuggingPriority(.required, for: .horizontal)

        // Use a filled capsule for Continue and Get Started, with space for larger text.
        var configuration = UIButton.Configuration.filled()
        configuration.baseBackgroundColor = appearance.tintColor
        configuration.baseForegroundColor = appearance.buttonTextColor
        configuration.cornerStyle = .capsule
        configuration.contentInsets = NSDirectionalEdgeInsets(top: 17, leading: 24, bottom: 17, trailing: 24)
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

        let footer = UIStackView(arrangedSubviews: [pageControl, primaryButton])
        footer.axis = .vertical
        footer.spacing = 12
        footer.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(navigation)
        view.addSubview(footer)

        // Constrain the controls to a readable width, while allowing the pages to span the safe area.
        let safe = view.safeAreaLayoutGuide
        let maximumWidth = max(200, appearance.maximumContentWidth)
        let navigationWidth = navigation.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -48)
        navigationWidth.priority = .defaultHigh
        let footerWidth = footer.widthAnchor.constraint(equalTo: safe.widthAnchor, constant: -48)
        footerWidth.priority = .defaultHigh
        let backWidth = backButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 44)
        let skipWidth = skipButton.widthAnchor.constraint(greaterThanOrEqualToConstant: 44)

        // A hidden arranged subview receives a zero-width constraint from UIStackView.
        backWidth.priority = .defaultHigh
        skipWidth.priority = .defaultHigh

        NSLayoutConstraint.activate([
            navigation.topAnchor.constraint(equalTo: safe.topAnchor, constant: 4),
            navigation.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            navigation.widthAnchor.constraint(lessThanOrEqualToConstant: maximumWidth),
            navigationWidth,
            navigation.heightAnchor.constraint(greaterThanOrEqualToConstant: 44),
            backWidth,
            skipWidth,
            footer.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
            footer.widthAnchor.constraint(lessThanOrEqualToConstant: maximumWidth),
            footerWidth,
            footer.bottomAnchor.constraint(equalTo: safe.bottomAnchor, constant: -12),
            primaryButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 54),
            collectionView.topAnchor.constraint(equalTo: navigation.bottomAnchor, constant: 8),
            collectionView.leadingAnchor.constraint(equalTo: safe.leadingAnchor),
            collectionView.trailingAnchor.constraint(equalTo: safe.trailingAnchor),
            collectionView.bottomAnchor.constraint(equalTo: footer.topAnchor, constant: -8)
        ])

        configureButtonFonts()
    }

    /// Applies Dynamic Type fonts to both standard and configuration-based buttons.
    private func configureButtonFonts() {
        let font = UIFont.preferredFont(forTextStyle: .body, compatibleWith: traitCollection)
        backButton.titleLabel?.font = font
        backButton.titleLabel?.adjustsFontForContentSizeCategory = true
        skipButton.titleLabel?.font = font
        skipButton.titleLabel?.adjustsFontForContentSizeCategory = true

        // UIButton.Configuration owns the primary title's attributes across state changes.
        primaryButton.configuration?.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { attributes in
            var result = attributes
            result.font = UIFont.preferredFont(forTextStyle: .headline)
            return result
        }
        primaryButton.titleLabel?.adjustsFontForContentSizeCategory = true
        primaryButton.titleLabel?.numberOfLines = 0
        primaryButton.titleLabel?.textAlignment = .center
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

    /// Replaces the previous page content and pins the new content to all four edges.
    /// - Parameter content: A fresh content view configured with the flow's current answers.
    func host(_ content: WelcomePageContentView) {
        // Media must stop before its content view leaves the hierarchy.
        pageContent?.deactivate()
        pageContent?.removeFromSuperview()
        pageContent = content

        content.translatesAutoresizingMaskIntoConstraints = false
        contentView.addSubview(content)
        NSLayoutConstraint.activate([
            content.leadingAnchor.constraint(equalTo: contentView.leadingAnchor),
            content.trailingAnchor.constraint(equalTo: contentView.trailingAnchor),
            content.topAnchor.constraint(equalTo: contentView.topAnchor),
            content.bottomAnchor.constraint(equalTo: contentView.bottomAnchor)
        ])
    }

    /// Removes the previous page so reused cells cannot retain active media or stale answers.
    override func prepareForReuse() {
        super.prepareForReuse()

        pageContent?.deactivate()
        pageContent?.removeFromSuperview()
        pageContent = nil
    }
}
