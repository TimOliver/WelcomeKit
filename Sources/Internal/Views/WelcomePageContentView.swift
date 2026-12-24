//
//  WelcomePageContentView.swift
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

/// Displays a single page's media, text, and selectable options.
/// The controller keeps one content view per page for the life of the flow and decides when it is active.
@MainActor
internal final class WelcomePageContentView: UIView {

    // MARK: - Content Views

    /// Allows tall content to scroll beneath the controller's navigation controls without moving them.
    private let scrollView = WelcomePageScrollView()

    /// The scroll view positions this group as a unit, leaving its children free to animate.
    private let composition: WelcomePageComposition

    /// Only the spacing for the current arrangement applies.
    private let columnLayout: WelcomePage.ColumnLayout
    private let stackedLayout: WelcomePage.StackedLayout

    /// During a horizontal bounce the pager clips at the screen edge instead of
    /// this page's moving edge, leaving room for media shadows in the exposed space.
    var allowsHorizontalOverflow: Bool {
        get { !scrollView.clipsToBounds }
        set { scrollView.clipsToBounds = !newValue }
    }

    // MARK: - Layout Constants

    /// Default side margin for standard pages. A page's overrides don't move the shared controls.
    nonisolated static let horizontalMargin: CGFloat = 32

    /// The share of the spare vertical space placed above content that fits without scrolling.
    /// Less than half places the content slightly above center, where it looks balanced.
    private static let verticalPositionRatio: CGFloat = 1 / 3

    /// The usual space above and below content tall enough to scroll. Roomy sheets use taller `margins`.
    nonisolated static let scrollingPadding: CGFloat = 24

    /// The least space above and below content that fits without scrolling. It avoids scrolling
    /// by only a few points when content nearly fits.
    private static let minimumFittingPadding: CGFloat = 8

    // MARK: - Arrangement

    /// How a page arranges its media and text.
    enum Arrangement {

        /// Media above the text, in one centered column.
        case stacked

        /// Text and options in a leading column, with media in a trailing column, for short screens.
        /// Pages without media stay stacked.
        case sideBySide
    }

    /// How this page arranges its media and text. The controller chooses it for the screen's shape.
    var arrangement: Arrangement = .stacked {
        didSet {
            guard arrangement != oldValue else { return }
            setNeedsLayout()
        }
    }

    // MARK: - Margins

    /// The space a page keeps between its content and the edges of its visible region.
    struct Margins: Equatable {

        /// The space between the content and each side.
        var horizontal: CGFloat

        /// The usual space above and below content tall enough to scroll, and the most a page
        /// keeps when its content fits.
        var vertical: CGFloat

        /// The margins for phones, full-screen flows, and sheets that need their room for content.
        static let standard = Margins(horizontal: WelcomePageContentView.horizontalMargin,
                                      vertical: WelcomePageContentView.scrollingPadding)

        /// The margins for a stacked sheet floating on a large screen, which has room to set its
        /// content further in from its edges than a phone screen does.
        static let roomySheet = Margins(horizontal: 56, vertical: 56)
    }

    /// The presentation's default margins. Measurement and layout apply the same page overrides.
    var margins = Margins.standard {
        didSet {
            guard margins != oldValue else { return }
            setNeedsLayout()
        }
    }

    // MARK: - Layout and Presentation State

    /// Whether the controller has activated this page's media lifecycle.
    private(set) var isActive = false

    /// Prepares the page's one-time entrance and restores its elements when the effect ends.
    private let entranceAnimator = WelcomePageEntranceAnimator()

    /// Whether the media has hidden its content for an entrance it hasn't played yet. It plays
    /// once per presentation, as the page first comes into view, since the page lives as long as the flow.
    private(set) var hasPendingMediaEntrance = false

    /// Called when the page scrolls vertically or lays out, so the controller can show a
    /// background behind its footer only while content flows beneath it.
    var onContentPositionChange: (() -> Void)?

    /// How far the page's content extends beneath the control bar at the current scroll position,
    /// in points. Negative while clear of the bar, and zero before layout. A top bar measures
    /// the content's leading edge as it scrolls upward; a footer measures its trailing edge.
    var contentDepthBeneathControls: CGFloat {
        guard bounds.height > 0 else { return 0 }

        // Find where the content currently sits on the page, including any vertical scrolling.
        let contentFrame = scrollView.convert(composition.frame, to: self)

        // Compare the content's top with a top bar, or its bottom with the footer or bottom inset.
        if let headerBottom = geometry.headerBottom {
            return headerBottom - contentFrame.minY
        }
        return contentFrame.maxY - (geometry.footerTop ?? bounds.height - geometry.contentInsets.bottom)
    }

    /// The element the controller should focus after settling on this page.
    var headingAccessibilityElement: Any? {
        composition.titleView
    }

    /// The row above the page that holds Back and Skip, which a page may move up into rather than scroll.
    struct NavigationRow: Equatable {

        /// The highest the page's content may start: the top of the buttons, or a minimum gap
        /// below the safe area when there are none.
        var top: CGFloat

        /// The frames of the visible navigation buttons, which the page's elements must clear.
        /// Empty in a side gutter, or on a single page without either button.
        var obstacles: [CGRect]
    }

    /// The space the page lays out in, clear of the controller's controls, which the controller
    /// measures for every page together. The page fills the viewport, but positions and scrolls
    /// its content clear of these regions.
    struct Geometry: Equatable {

        /// The edges of the page covered by the controller's navigation controls, footer, and safe area.
        var contentInsets: UIEdgeInsets = .zero

        /// The control bar's bottom edge when it sits above the page, or `nil` for a footer.
        /// The controller uses this edge to show blur only as content scrolls beneath the top bar.
        var headerBottom: CGFloat?

        /// The footer's actual top edge in this view's coordinates. Normal content insets include
        /// a little extra clearance; an overflowing page can use that space to fit against the edge.
        /// Standalone pages without a footer use their bottom content inset instead.
        var footerTop: CGFloat?

        /// The first footer control's top edge. A page that fits before it can use the background's
        /// empty margin without retaining scroll padding. Standalone pages fall back to `footerTop`.
        var footerContentBottom: CGFloat?

        /// The navigation row this page may reclaim, or `nil` when the controls share one compact bar.
        var navigationRow: NavigationRow?
    }

    /// The space the page lays out in, which the controller updates whenever its controls move.
    var geometry = Geometry() {
        didSet {
            guard geometry != oldValue else { return }
            // The indicator stays clear of the controls above and below, but sits at the screen's edge.
            scrollView.verticalScrollIndicatorInsets = UIEdgeInsets(top: geometry.contentInsets.top, left: 0,
                                                                    bottom: geometry.contentInsets.bottom, right: 0)
            setNeedsLayout()
        }
    }

    // MARK: - Initialization

    /// Creates the page's view hierarchy with each option at its configured initial selection.
    /// A page with an entrance starts hidden until the controller asks it to appear.
    init(
        page: WelcomePage,
        appearance: WelcomeAppearance,
        entrance: WelcomeEntrance? = nil,
        onSelectionChanged: @escaping (WelcomeOption.ID, Bool) -> Void
    ) {
        composition = WelcomePageComposition(page: page, appearance: appearance, onSelectionChanged: onSelectionChanged)
        columnLayout = page.columnLayout
        stackedLayout = page.stackedLayout
        super.init(frame: .zero)

        // The controller draws the shared background. Transparent pages can scale without
        // exposing a page-shaped edge during a full-screen transition.
        configureLayout(pageID: page.id)

        // Hide the media before the page can be swiped into view. VoiceOver skips the entrance.
        if let media = composition.mediaView, !UIAccessibility.isVoiceOverRunning {
            media.prepareForEntrance()
            hasPendingMediaEntrance = true
        }

        // Keep the first page hidden until its entrance starts.
        if let entrance {
            entranceAnimator.prepare(entrance, elements: composition.entranceElementViews())
        }
    }

    /// Page views require their page and selection callback at initialization.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(page:appearance:onSelectionChanged:)")
    }

    // MARK: - Measurement

    /// The height of the page including its own top and bottom padding, measured at the
    /// same width it will have inside its side margins.
    /// Pages without media stay stacked. The controller uses it to size a sheet to the flow's
    /// tallest page. Measure after a trait change has reached the page, since its labels scale
    /// text for their own traits.
    func fittingHeight(forWidth width: CGFloat, arrangement: Arrangement, margins defaults: Margins) -> CGFloat {
        let margins = resolvedMargins(for: arrangement, defaults: defaults)
        let available = contentWidth(in: width, arrangement: arrangement, margins: margins)
        let space = CGSize(width: available, height: .greatestFiniteMagnitude)
        let size = composition.layout(in: space, sideBySide: usesColumns(for: arrangement), applyingFor: nil)
        return size.height + margins.vertical * 2
    }

    private func resolvedMargins(for arrangement: Arrangement, defaults: Margins) -> Margins {
        guard !usesColumns(for: arrangement) else { return defaults }
        return Margins(horizontal: max(0, stackedLayout.horizontalMargin ?? defaults.horizontal),
                       vertical: max(0, stackedLayout.verticalMargin ?? defaults.vertical))
    }

    /// Keep the sheet measurement and the displayed page at the same wrapping width.
    private func contentWidth(in width: CGFloat, arrangement: Arrangement, margins: Margins) -> CGFloat {
        guard usesColumns(for: arrangement) else { return max(0, width - 2 * margins.horizontal) }
        return max(0, width - max(0, columnLayout.leadingMargin) - max(0, columnLayout.trailingMargin))
    }

    /// Without media a page keeps a single readable column, even in a short window.
    private func usesColumns(for arrangement: Arrangement) -> Bool {
        arrangement == .sideBySide && composition.mediaView != nil
    }

    // MARK: - Layout and Trait Changes

    /// Measures the page from top to bottom, centering content that fits between the controller's controls.
    override func layoutSubviews() {
        super.layoutSubviews()

        // The scroll view fills the whole page, so content can scroll beneath the controls.
        scrollView.frame = bounds

        let (compositionFrame, containerHeight) = layoutContent()

        // A resize interrupts a running entrance, but leaves a prepared page hidden.
        if composition.bounds.size != compositionFrame.size, entranceAnimator.isAnimating {
            entranceAnimator.finish()
        }

        // Apply the content's resting frame, and let the scroll view cover the whole container.
        composition.frame = compositionFrame
        scrollView.contentSize = CGSize(width: bounds.width, height: containerHeight)

        // Keep a previous scroll position valid after rotation or a smaller text setting.
        // Leave active gestures alone so the scroll view retains its normal rubber banding.
        if !scrollView.isDragging && !scrollView.isDecelerating {
            let maximumOffset = max(0, containerHeight - scrollView.bounds.height)
            let offset = min(max(0, scrollView.contentOffset.y), maximumOffset)
            scrollView.contentOffset = CGPoint(x: 0, y: offset)
        }

        // A resize or text size change can move the content's bottom without scrolling.
        onContentPositionChange?()
    }

    /// Lay out the elements before testing their clearance against Back and Skip.
    /// The resting frame and scrollable height are independent of the current scroll offset.
    private func layoutContent() -> (frame: CGRect, scrollHeight: CGFloat) {
        // Lay out within the region left uncovered by the controller's bar, footer, and safe area.
        let contentInsets = geometry.contentInsets
        let visibleBounds = bounds.inset(by: contentInsets)

        // Offer the padded viewport to the content. Taller media and text can still scroll.
        let margins = resolvedMargins(for: arrangement, defaults: self.margins)
        let width = contentWidth(in: visibleBounds.width, arrangement: arrangement, margins: margins)
        let space = CGSize(width: width, height: max(0, visibleBounds.height - margins.vertical * 2))
        let sideBySide = usesColumns(for: arrangement)
        // A single bar already leaves clearance at both ends of the viewport.
        // Give wrapped text that full height without changing the media's size.
        let compactBar = sideBySide && geometry.navigationRow == nil &&
            (geometry.headerBottom != nil || geometry.footerTop != nil)
        let size = composition.layout(in: space, sideBySide: sideBySide,
                                      columnTextHeight: compactBar ? visibleBounds.height : .greatestFiniteMagnitude,
                                      applyingFor: effectiveUserInterfaceLayoutDirection)
        let positionRatio = sideBySide ? 0.5 : Self.verticalPositionRatio
        let leading = sideBySide ? min(visibleBounds.width, max(0, columnLayout.leadingMargin)) : margins.horizontal
        let origin = leading + (width - size.width) / 2
        let compositionX = effectiveUserInterfaceLayoutDirection == .rightToLeft
            ? visibleBounds.maxX - origin - size.width : visibleBounds.minX + origin
        let contentHeight = size.height

        // Balanced content can give up some padding on both sides instead of scrolling by only
        // a sliver. Side-by-side columns sit centered; stacked content sits slightly above center.
        let minimumPadding = compactBar ? 0 : min(Self.minimumFittingPadding, margins.vertical)
        let fitsWithoutScrolling = contentHeight + minimumPadding * 2 <= visibleBounds.height
        let padding = fitsWithoutScrolling
            ? min(margins.vertical, (visibleBounds.height - contentHeight) / 2)
            : margins.vertical

        // Make the container at least the page's height, and tall enough to scroll the padded content clear.
        let verticalInsets = contentInsets.top + contentInsets.bottom
        let containerHeight = max(bounds.height, contentHeight + padding * 2 + verticalInsets)

        // Place the content within the container's spare height, never nearer the controls than the padding.
        let spareHeight = containerHeight - verticalInsets - contentHeight
        let offset = max(padding, spareHeight * positionRatio)
        let compositionFrame = CGRect(x: compositionX, y: contentInsets.top + offset,
                                      width: size.width, height: contentHeight)

        // If the content clears the buttons, it can share the navigation row.
        guard let row = geometry.navigationRow else { return (compositionFrame, containerHeight) }
        return position(compositionFrame, containerHeight: containerHeight, below: row, padding: padding)
    }

    /// Keeps the content below the navigation row's top, and lets a page that would scroll rise
    /// into the row instead, as long as its elements clear the visible Back and Skip buttons.
    /// Takes the composition's balanced frame and returns its final frame, each paired with the
    /// scrollable height it needs.
    ///
    /// Normally the content is already below the row, but a side gutter leaves no button row to
    /// give the page breathing room above it. Resting element frames keep this decision
    /// independent of scrolling and entrance animation.
    private func position(_ frame: CGRect, containerHeight: CGFloat, below row: NavigationRow,
                          padding: CGFloat) -> (CGRect, CGFloat) {
        var frame = frame
        var containerHeight = containerHeight

        // Respect the top clearance, and use it for scrolling pages without a button row
        // instead of adding the usual scrolling padding above the content as well.
        if frame.minY < row.top || (containerHeight > bounds.height && row.obstacles.isEmpty) {
            frame.origin.y = row.top
            containerHeight = max(bounds.height, frame.maxY + geometry.contentInsets.bottom + padding)
        }

        // A page that fits already has its place.
        guard containerHeight > bounds.height else { return (frame, containerHeight) }

        // Otherwise, try moving it up just far enough to end at the footer's controls, removing
        // its trailing scroll padding. Move it up only when needed, preserving its top gap if it
        // already fits. Fractional view sizes can leave an exact fit just below the row's top
        // after subtraction.
        var candidate = frame
        let bottomLimit = geometry.footerContentBottom ?? geometry.footerTop ?? bounds.maxY - geometry.contentInsets.bottom
        candidate.origin.y = min(frame.minY, bottomLimit - frame.height)
        guard candidate.minY + 0.001 >= row.top,
              !composition.elements(at: candidate.origin, intersect: row.obstacles) else {
            return (frame, containerHeight)
        }

        // The page now fits without scrolling.
        return (candidate, bounds.height)
    }

    /// Refreshes text and media sizing when the user's preferred text size changes.
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            composition.configureText()
            setNeedsLayout()
        }
    }

    // MARK: - Page Lifecycle

    /// Activates settled media and starts any entrance that didn't begin during presentation.
    @discardableResult
    func activate() -> TimeInterval {
        guard !isActive else { return 0 }
        isActive = true
        composition.mediaView?.didBecomeActive()
        return startEntrance()
    }

    /// Starts the page and media together without activating playback. Returns the time
    /// until the last fade finishes, or zero if the page's entrance has already started.
    func startEntrance() -> TimeInterval {
        let entranceDuration = entranceAnimator.start(in: self)
        revealMedia()
        return entranceDuration
    }

    /// Plays the media's prepared entrance, once, with its layout current. The controller calls
    /// this as the page comes into view, before it settles, and activation calls it otherwise.
    func revealMedia() {
        guard hasPendingMediaEntrance, let mediaView = composition.mediaView else { return }
        hasPendingMediaEntrance = false

        // The media was hidden when it was created, so it must be revealed even if VoiceOver
        // has started since; without movement, so the reveal is brief.
        layoutIfNeeded()
        let reducingMotion = UIAccessibility.isReduceMotionEnabled || UIAccessibility.isVoiceOverRunning
        mediaView.playEntrance(reducingMotion: reducingMotion)
    }

    /// Restore each element to its resting appearance when the flow interrupts the entrance.
    func finishEntrance() {
        entranceAnimator.finish()
    }

    /// Suspend playback independently of the entrance, which can still be visible during a swipe.
    func deactivate() {
        guard isActive else { return }
        isActive = false
        composition.mediaView?.didResignActive()
    }

    // MARK: - View Configuration

    /// Creates a vertically centered composition that can grow into scrollable content.
    private func configureLayout(pageID: WelcomePage.ID) {
        // Keep the page's vertical scrolling independent of the outer horizontal pager.
        scrollView.alwaysBounceVertical = false
        scrollView.isDirectionalLockEnabled = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never

        // The indicator insets already include the safe area, so UIKit mustn't add it a second time.
        scrollView.automaticallyAdjustsScrollIndicatorInsets = false

        // Identify the scroll view for UI tests, and watch it to report scrolling to the controller.
        scrollView.accessibilityIdentifier = "welcome.content.\(pageID.rawValue)"
        scrollView.delegate = self
        addSubview(scrollView)

        // The scroll view's content size supplies the padding around this group.
        scrollView.addSubview(composition)
    }
}

// MARK: - Scroll View Delegate

extension WelcomePageContentView: UIScrollViewDelegate {

    /// Reports vertical scrolling, which moves the content relative to the footer.
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        onContentPositionChange?()
    }
}
