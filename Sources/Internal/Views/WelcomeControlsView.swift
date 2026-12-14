//
//  WelcomeControlsView.swift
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

/// Overlays the pages with Back, Skip, the primary action, and progress. It owns their appearance,
/// frames, and entrance; the controller supplies the page state and decides what each action does.
/// Empty space, including the bar's blurred background, passes touches through to the pages.
@MainActor
internal final class WelcomeControlsView: UIView {

    // MARK: - Events

    /// Requests the previous page.
    var onBack: (() -> Void)?

    /// Requests an early exit from the flow.
    var onSkip: (() -> Void)?

    /// Requests the next page or completion, as decided by the controller.
    var onAdvance: (() -> Void)?

    /// Requests a new controller layout when a title or font changes the controls' measured size.
    var onSizeChange: (() -> Void)?

    // MARK: - Controls

    private let appearance: WelcomeAppearance
    private let strings: WelcomeStrings
    private let backButton: UIButton
    private let skipButton: UIButton
    private let skipSizes: (title: CGSize, icon: CGSize)
    private let primaryButton: UIButton
    private let pageControl = UIPageControl()

    /// Blurs page content beneath the controls, following either screen edge. It's decorative:
    /// the controls are siblings above it, and empty space passes touches through to the page.
    let backgroundView = UIVisualEffectView(effect: nil)

    /// The background's blur. Setting the effect, rather than fading opacity, keeps the blur
    /// rendering correctly while it animates.
    private let backgroundBlur = UIBlurEffect(style: .systemThinMaterial)

    /// The indicator's frames without and with Back beside it, in the overlay's coordinates.
    private var pageIndicatorSlide: (withoutBack: CGRect, withBack: CGRect)?

    /// The live scroll position, retained so the entrance fade can also update Back and Skip.
    private var pagePosition: CGFloat = 0

    /// Keeps a navigation button in the hierarchy until its animated fade-out finishes.
    private var isAnimatingPageChange = false

    /// The latest content overlap and animation preference, also used when the entrance ends.
    private var backgroundVisibility = (shows: false, animated: false)

    // MARK: - Entrance State

    private var entranceVisibility: CGFloat = 1
    private var isAwaitingEntrance = false
    private var entranceTask: Task<Void, Never>?
    private var skipAnimator: UIViewPropertyAnimator?
    private var entranceAnimator: UIViewPropertyAnimator?

    // MARK: - Creation

    /// Creates the persistent controls, optionally hidden until the first page's entrance ends.
    init(numberOfPages: Int, appearance: WelcomeAppearance, strings: WelcomeStrings, animatesEntrance: Bool) {
        self.appearance = appearance
        self.strings = strings
        backButton = WelcomeButtons.makeBack(title: strings.back)
        skipButton = WelcomeButtons.makeSkip(title: strings.skip)

        // Skip's title and font are fixed for the flow. Measure both styles before display
        // so the current icon never makes the title appear to fit on the next layout pass.
        let titleSize = WelcomeButtons.navigationSize(skipButton)
        WelcomeButtons.setSkip(skipButton, showsIcon: true, title: strings.skip)
        skipSizes = (titleSize, WelcomeButtons.navigationSize(skipButton))
        WelcomeButtons.setSkip(skipButton, showsIcon: false, title: strings.skip)

        primaryButton = WelcomeButtons.makePrimary(textColor: appearance.buttonTextColor)
        super.init(frame: .zero)

        isOpaque = false
        accessibilityIdentifier = "welcome.controls"
        backgroundView.isUserInteractionEnabled = false
        backgroundView.accessibilityIdentifier = "welcome.footer.background"

        // Progress is informational; buttons and horizontal swipes drive navigation.
        pageControl.numberOfPages = numberOfPages
        pageControl.currentPageIndicatorTintColor = appearance.titleColor
        pageControl.pageIndicatorTintColor = appearance.captionColor.withAlphaComponent(0.35)
        pageControl.isUserInteractionEnabled = false
        pageControl.accessibilityTraits = .staticText
        pageControl.accessibilityIdentifier = "welcome.progress"

        // Every control shares the overlay's coordinates, above the decorative background.
        addSubview(backgroundView)
        addSubview(pageControl)
        addSubview(primaryButton)
        addSubview(backButton)
        addSubview(skipButton)

        backButton.addAction(UIAction { [weak self] _ in self?.onBack?() }, for: .touchUpInside)
        skipButton.addAction(UIAction { [weak self] _ in self?.onSkip?() }, for: .touchUpInside)
        primaryButton.addAction(UIAction { [weak self] _ in self?.onAdvance?() }, for: .touchUpInside)
        WelcomeButtons.applyPrimaryFont(to: primaryButton, for: traitCollection)

        // VoiceOver skips the entrance, so its controls are available immediately.
        if animatesEntrance, !UIAccessibility.isVoiceOverRunning {
            isAwaitingEntrance = true
            setEntranceVisibility(0)
        }
    }

    /// The controls need a page count, localized titles and the initial entrance state.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(numberOfPages:appearance:strings:animatesEntrance:).")
    }

    // MARK: - Measurement and Layout

    /// Measures the live controls without changing their frames, also used when fitting a sheet.
    func measure(in environment: WelcomeControlsLayout.Environment) -> WelcomeControlsLayout.Result {
        let measurements = WelcomeControlsLayout.Measurements(back: backButton, skip: skipSizes,
                                                              primary: primaryButton, pageControl: pageControl,
                                                              isCompact: environment.isCompact)
        return WelcomeControlsLayout(environment: environment,
                                     maximumContentWidth: appearance.maximumContentWidth,
                                     measurements: measurements).makeLayout()
    }

    /// Applies the control frames and returns the same layout so pages can keep clear of them.
    /// The overlay fills the controller, so both use the environment's coordinate space.
    func applyLayout(in environment: WelcomeControlsLayout.Environment) -> WelcomeControlsLayout.Result {
        // A compact row uses the system's standard button height; other layouts keep it large.
        let size: UIButton.Configuration.Size = environment.isCompact ? .medium : .large
        if primaryButton.configuration?.buttonSize != size {
            primaryButton.configuration?.buttonSize = size
        }
        let layout = measure(in: environment)
        let frames = layout.controls
        WelcomeButtons.setSkip(skipButton, showsIcon: frames.showsSkipIcon, title: strings.skip)
        backButton.frame = frames.back
        skipButton.frame = frames.skip
        backgroundView.frame = layout.background
        if #unavailable(iOS 26.0) {
            // Select the two outer corners for the material's radius without masking its contents.
            backgroundView.layer.maskedCorners = layout.isAtTop
                ? [.layerMinXMinYCorner, .layerMaxXMinYCorner] : [.layerMinXMaxYCorner, .layerMaxXMaxYCorner]
        }

        let primaryWidthChanged = abs(primaryButton.bounds.width - frames.primary.width) > 0.5
        primaryButton.frame = frames.primary

        // Resizing during rotation does not always reach the button's own layout. Center its
        // title here so it moves with the button throughout the same animation.
        if primaryWidthChanged {
            primaryButton.setNeedsLayout()
            primaryButton.layoutIfNeeded()
        }
        pageIndicatorSlide = frames.progressWithoutBack.map { (withoutBack: $0, withBack: frames.progress) }
        if pageIndicatorSlide == nil {
            pageControl.frame = frames.progress
        } else {
            updatePageIndicatorPosition()
        }
        return layout
    }

    /// Refreshes the primary font and asks the controller to remeasure its surrounding page space.
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            WelcomeButtons.applyPrimaryFont(to: primaryButton, for: traitCollection)
            onSizeChange?()
        }
    }

    /// Returns only a control hit, leaving empty space available for paging and vertical scrolling.
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        let hit = super.hitTest(point, with: event)
        return hit === self ? nil : hit
    }

    // MARK: - Page State

    /// Renders the controller's current position and destination without making navigation decisions.
    func update(pagePosition: CGFloat, displayedPage: Int, isAnimatingPageChange: Bool, isEnabled: Bool) {
        self.pagePosition = pagePosition
        self.isAnimatingPageChange = isAnimatingPageChange
        updateNavigationVisibility()

        // Keep controls enabled throughout transitions; each action decides how to handle another tap.
        backButton.isEnabled = isEnabled
        skipButton.isEnabled = isEnabled
        primaryButton.isEnabled = isEnabled
        if pageControl.currentPage != displayedPage {
            pageControl.currentPage = displayedPage
        }

        // A new title can wrap differently and change the page's available height.
        let title = displayedPage == pageControl.numberOfPages - 1 ? strings.getStarted : strings.continue
        if primaryButton.configuration?.title != title {
            primaryButton.configuration?.title = title
            onSizeChange?()
        }
    }

    /// Fades Back and Skip over the first and last page gaps, held back during the entrance.
    private func updateNavigationVisibility() {
        let lastIndex = CGFloat(pageControl.numberOfPages - 1)
        setVisibility(min(max(pagePosition, 0), 1) * entranceVisibility, of: backButton)
        // Once Skip starts fading in, a swipe must still be able to fade it out on the last page.
        let skipVisibility = skipAnimator == nil ? entranceVisibility : 1
        setVisibility(min(max(lastIndex - pagePosition, 0), 1) * skipVisibility, of: skipButton)
        updatePageIndicatorPosition()
    }

    /// Removes invisible buttons from hit testing and VoiceOver once their animation finishes.
    private func setVisibility(_ alpha: CGFloat, of button: UIButton) {
        button.alpha = alpha
        if alpha >= 0.01 {
            button.isHidden = false
        } else if !isAnimatingPageChange {
            button.isHidden = true
        }
    }

    /// Slides the compact indicator toward Back's place while Back fades away.
    private func updatePageIndicatorPosition() {
        guard let slide = pageIndicatorSlide else { return }
        let progress = min(max(pagePosition, 0), 1)
        let x = slide.withoutBack.minX + (slide.withBack.minX - slide.withoutBack.minX) * progress
        pageControl.frame = CGRect(x: x, y: slide.withBack.minY,
                                   width: slide.withBack.width, height: slide.withBack.height)
    }

    // MARK: - Background

    /// Round only the edge of the material that meets the sheet or window. The inner edge
    /// stays straight as the content scrolls under the controls.
    @available(iOS 26.0, *)
    func updateBackgroundCorners(radius: UICornerRadius) {
        let atTop = backgroundView.frame.minY == 0
        let corners = UICornerConfiguration.corners(
            topLeftRadius: atTop ? radius : nil, topRightRadius: atTop ? radius : nil,
            bottomLeftRadius: atTop ? nil : radius, bottomRightRadius: atTop ? nil : radius
        )
        if backgroundView.cornerConfiguration != corners {
            backgroundView.cornerConfiguration = corners
        }
    }

    /// Shows the blur while content flows beneath the bar, waiting until its controls have appeared.
    func setShowsBackground(_ shows: Bool, animated: Bool) {
        backgroundVisibility = (shows, animated)
        updateBackground()
    }

    /// Blurs the background in or out over a short linear animation, or applies it at once.
    private func updateBackground() {
        let shows = backgroundVisibility.shows && entranceVisibility > 0.5
        guard shows != (backgroundView.effect != nil) else { return }
        let update = { [self] in backgroundView.effect = shows ? backgroundBlur : nil }
        if backgroundVisibility.animated {
            UIView.animate(withDuration: 0.25, delay: 0,
                           options: [.beginFromCurrentState, .allowUserInteraction, .curveLinear],
                           animations: update)
        } else {
            update()
        }
    }

    // MARK: - Entrance

    /// Fades the controls in over the final moments of the first page's entrance.
    func reveal(endingWith entranceDuration: TimeInterval) {
        guard isAwaitingEntrance, entranceTask == nil, entranceAnimator == nil else { return }
        guard entranceDuration > 0 else {
            finishEntrance()
            return
        }

        // Waiting before creating the animator keeps the invisible controls untappable during
        // the delay. An animator's delay would apply their final model opacity immediately.
        let delay = max(0, entranceDuration - 0.4)
        // Limit Skip's head start to the available delay so short entrances still finish on time.
        let skipLead = pageControl.numberOfPages > 1 ? min(delay, 0.17) : 0
        let fadeDuration = min(0.9, entranceDuration)
        entranceTask = Task { [weak self] in
            await WelcomeEntrance.pause(for: delay - skipLead)
            if skipLead > 0 {
                guard !Task.isCancelled else { return }
                self?.startSkipFade(duration: fadeDuration)
                await WelcomeEntrance.pause(for: skipLead)
            }
            guard !Task.isCancelled, let self else { return }
            self.entranceTask = nil
            self.startEntranceFade(duration: fadeDuration)
        }
    }

    /// Stops a pending or active fade and leaves every control at its current page's resting opacity.
    func finishEntrance() {
        guard isAwaitingEntrance else { return }
        entranceTask?.cancel()
        entranceTask = nil
        for case let animator? in [skipAnimator, entranceAnimator] where animator.state == .active {
            animator.stopAnimation(true)
        }
        skipAnimator = nil
        entranceAnimator = nil
        isAwaitingEntrance = false
        setEntranceVisibility(1)
    }

    /// Reveal Skip at its current page position while the rest of the controls stay hidden.
    private func startSkipFade(duration: TimeInterval) {
        skipAnimator = UIViewPropertyAnimator(duration: duration, curve: .linear) { [weak self] in
            self?.updateNavigationVisibility()
        }
        skipAnimator?.startAnimation()
    }

    /// The footer fades last, so its completion releases both animators.
    private func startEntranceFade(duration: TimeInterval) {
        let animator = UIViewPropertyAnimator(duration: duration, curve: .linear) { [weak self] in
            self?.setEntranceVisibility(1)
        }
        animator.addCompletion { [weak self] _ in
            self?.skipAnimator = nil
            self?.entranceAnimator = nil
            self?.isAwaitingEntrance = false
        }
        entranceAnimator = animator
        animator.startAnimation()
    }

    /// Fades progress and the primary action together with Back and the background.
    private func setEntranceVisibility(_ alpha: CGFloat) {
        pageControl.alpha = alpha
        primaryButton.alpha = alpha
        entranceVisibility = alpha
        updateBackground()
        updateNavigationVisibility()
    }
}
