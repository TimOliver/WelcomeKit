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

    // MARK: - Page Configuration

    /// The page displayed by this view.
    private let page: WelcomePage

    /// The colors, fonts, and maximum width supplied by the host.
    private let appearance: WelcomeAppearance

    // MARK: - Content Views

    /// Allows tall content to scroll beneath the controller's navigation controls without moving them.
    private let scrollView = WelcomePageScrollView()

    /// Fills at least the viewport height so shorter content can be vertically centered.
    private let contentContainer = UIView()

    /// Groups the media, text, and option rows for positioning.
    private let composition = UIView()

    /// The page heading, with one label per line, also used as the destination for accessibility focus.
    private let titleView = WelcomeTitleView()

    /// The optional main description below the heading.
    private let bodyLabel = UILabel()

    /// The optional secondary description below the body.
    private let captionLabel = UILabel()

    /// Persistent option controls in the page's display order.
    private var optionRows: [WelcomeOptionRow] = []

    /// The custom media view created for this page, if one was supplied.
    private var mediaView: (any WelcomeMediaView)?

    // MARK: - Layout Constants

    /// The space between the content and each side of the visible region. The controller aligns
    /// the controls beneath the content with it.
    static let horizontalMargin: CGFloat = 32

    /// The share of the spare vertical space placed above content that fits without scrolling.
    /// Less than half places the content slightly above center, where it looks balanced.
    private static let verticalPositionRatio: CGFloat = 1 / 3

    /// The usual space above and below content tall enough to scroll.
    static let scrollingPadding: CGFloat = 24

    /// The least space above and below content that fits without scrolling. It avoids scrolling
    /// by only a few points when content nearly fits.
    private static let minimumFittingPadding: CGFloat = 8

    /// The space between the text and media columns when they sit side by side.
    private static let columnGap: CGFloat = 40

    /// The text column's share of the width when the columns sit side by side.
    private static let textColumnShare: CGFloat = 0.55

    /// The narrowest the text column becomes when media beside it needs more than its share.
    private static let minimumTextColumnWidth: CGFloat = 240

    /// The widest the two columns grow together, so they don't drift apart on large screens.
    static let maximumSideBySideWidth: CGFloat = 980

    /// How much longer each element's rise runs than its fade, as a multiple of the entrance
    /// duration. The spring's tail keeps the element drifting subtly after it has become legible.
    private static let entranceRiseMultiplier: Double = 1.6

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

    // MARK: - Layout and Presentation State

    /// The space offered to the media in one arrangement, rounded so tiny changes reuse a measurement.
    private struct MediaSizeKey: Hashable {
        let arrangement: Arrangement
        let width: CGFloat
        let height: CGFloat

        init(_ arrangement: Arrangement, fitting size: CGSize) {
            self.arrangement = arrangement
            width = size.width.rounded()
            height = size.height.rounded()
        }
    }

    /// The sizes the media chose for each space it has been offered, so sheet measurement and
    /// layout share results. Cleared when the text size changes, which may change the media.
    private var mediaSizes: [MediaSizeKey: CGSize] = [:]

    /// Whether the controller has activated this page's media lifecycle.
    private(set) var isActive = false

    /// The entrance this page will play when it activates, if it has been prepared for one.
    private var pendingEntrance: WelcomeEntrance?

    /// The running entrance animations, retained so they can be interrupted.
    private var entranceAnimators: [UIViewPropertyAnimator] = []

    /// The elements the entrance has hidden, blurred, or moved, restored when it ends.
    private var entranceElements: [UIView] = []

    /// Called when the page scrolls vertically or lays out, so the controller can show a
    /// background behind its footer only while content flows beneath it.
    var onContentPositionChange: (() -> Void)?

    /// How far the page's content extends beneath the control bar at the current scroll position,
    /// in points. Negative while clear of the bar, and zero before layout. A top bar measures
    /// the content's leading edge as it scrolls upward; a footer measures its trailing edge.
    var contentDepthBeneathControls: CGFloat {
        guard bounds.height > 0 else { return 0 }

        // Find where the content currently sits on the page, including any vertical scrolling.
        let contentFrame = contentContainer.convert(composition.frame, to: self)

        // Compare the content's top with a top bar, or its bottom with the footer or bottom inset.
        if let headerBottom {
            return headerBottom - contentFrame.minY
        }
        return contentFrame.maxY - (footerTop ?? bounds.height - contentInsets.bottom)
    }

    /// The control bar's bottom edge when it sits above the page, or `nil` for a footer.
    /// The controller uses this edge to show blur only as content scrolls beneath the top bar.
    var headerBottom: CGFloat?

    /// The footer's actual top edge in this view's coordinates. Normal content insets include
    /// a little extra clearance; an overflowing page can use that space to fit against the edge.
    /// Standalone pages without a footer use their bottom content inset instead.
    var footerTop: CGFloat? {
        didSet {
            guard footerTop != oldValue else { return }
            setNeedsLayout()
        }
    }

    /// The element the controller should focus after settling on this page.
    var headingAccessibilityElement: Any? {
        titleView
    }

    /// The row above the page that holds Back and Skip, which a page may move up into rather than scroll.
    struct NavigationRow: Equatable {

        /// The safe area's top edge in the page's coordinates.
        var safeTop: CGFloat

        /// The frames of the visible navigation buttons, which the page's elements must clear.
        /// Empty in a side gutter, or on a single page without either button.
        var obstacles: [CGRect]

        /// The minimum space below the safe area's top without a button row above the content,
        /// such as when navigation sits beside the page. It keeps artwork away from the screen edge.
        static let minimumTopPaddingWithoutButtons: CGFloat = 32

        /// The highest the page's content may start: the top of the buttons, or the minimum
        /// padding below the safe area when there are none.
        var top: CGFloat {
            obstacles.map(\.minY).min() ?? safeTop + Self.minimumTopPaddingWithoutButtons
        }
    }

    /// The navigation row this page may reclaim, or `nil` when the controls share one compact bar.
    var navigationRow: NavigationRow? {
        didSet {
            guard navigationRow != oldValue else { return }
            setNeedsLayout()
        }
    }

    /// The edges of the page covered by the controller's navigation controls, footer, and safe area.
    /// The page fills the viewport, but positions and scrolls its content clear of these regions.
    var contentInsets: UIEdgeInsets = .zero {
        didSet {
            guard contentInsets != oldValue else { return }
            // The indicator stays clear of the controls above and below, but sits at the screen's edge.
            scrollView.verticalScrollIndicatorInsets = UIEdgeInsets(top: contentInsets.top, left: 0,
                                                                    bottom: contentInsets.bottom, right: 0)
            setNeedsLayout()
        }
    }

    // MARK: - Initialization

    /// Creates the page's view hierarchy with each option at its configured initial selection.
    /// - Parameters:
    ///   - page: The page to display.
    ///   - appearance: The shared appearance for this welcome flow.
    ///   - entrance: An entrance the page may play when it first activates. The page starts
    ///     hidden so it doesn't appear fully drawn during the controller's presentation.
    ///   - onSelectionChanged: Reports an option identifier and its new selection to the controller.
    init(
        page: WelcomePage,
        appearance: WelcomeAppearance,
        entrance: WelcomeEntrance? = nil,
        onSelectionChanged: @escaping (WelcomeOption.ID, Bool) -> Void
    ) {
        // Store the page's configuration before the view hierarchy is built from it.
        self.page = page
        self.appearance = appearance
        super.init(frame: .zero)

        // The controller draws the shared background. Keeping pages transparent lets their
        // content scale during a full-screen transition without exposing a page-shaped edge.
        // Build the shared text and scrolling layout before adding the page's media and options.
        configureLayout()
        configureText()

        // The media view lives as long as this content view, which lives as long as the flow.
        if let media = page.media {
            let view = media.makeView()
            mediaView = view
            composition.insertSubview(view, at: 0)
        }

        // The rows hold the user's current answers and report every change to the controller.
        for option in page.options {
            let row = WelcomeOptionRow(
                option: option,
                appearance: appearance,
                isSelected: option.initiallySelected
            ) { isSelected in
                onSelectionChanged(option.id, isSelected)
            }
            row.accessibilityIdentifier = "welcome.option.\(page.id.rawValue).\(option.id.rawValue)"
            optionRows.append(row)
            composition.addSubview(row)
        }

        // Hide the page's elements now if it will play an entrance when it first activates.
        if let entrance {
            prepareEntrance(entrance)
        }
    }

    /// Page views require their page and selection callback at initialization.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(page:appearance:onSelectionChanged:)")
    }

    // MARK: - Measurement

    /// The height the page's media and text need stacked in one column of the given width, as on
    /// a tall screen. The controller uses it to size a sheet to the flow's tallest page. Measure
    /// after a trait change has reached the page, since its labels scale text for their own traits.
    /// - Parameter width: The content column's width.
    /// - Returns: The column's height, without the padding the page keeps around it.
    func stackedHeight(forWidth width: CGFloat) -> CGFloat {
        let mediaHeight = mediaView == nil ? 0 : mediaSize(.stacked, fitting: CGSize(width: width, height: 0)).height + 36
        return mediaHeight + layoutText(width: width, origin: nil).height
    }

    /// The height of the page's content beside its media, at a width, as it lays out on a short
    /// screen. The controller uses it to size a wide sheet to the flow's tallest page.
    /// - Parameter width: The content's width, for both columns and the gap between them.
    /// - Returns: The taller column's height, without the padding the page keeps around it.
    func sideBySideHeight(forWidth width: CGFloat) -> CGFloat {
        guard let mediaView else {
            return layoutText(width: width, origin: nil).height
        }

        // Measure the text and media in their own columns, and use whichever is taller.
        let columns = sideBySideColumns(forWidth: width, mediaView: mediaView)
        let media = mediaSize(.sideBySide, fitting: CGSize(width: columns.media, height: .greatestFiniteMagnitude))
        return max(layoutText(width: columns.text, origin: nil).height, media.height)
    }

    /// Splits a width into the text and media columns beside each other.
    /// - Parameters:
    ///   - width: The width for both columns and the gap between them.
    ///   - mediaView: The media, which may ask for a wider column than its usual share.
    /// - Returns: Each column's width.
    private func sideBySideColumns(forWidth width: CGFloat, mediaView: any WelcomeMediaView) -> (text: CGFloat, media: CGFloat) {
        // Media that compresses poorly can claim more than its usual share, but the text keeps a
        // readable width.
        let columnsWidth = max(0, width - Self.columnGap)
        let mediaMinimum = min(mediaView.minimumWidthBesideText, columnsWidth - Self.minimumTextColumnWidth)
        let textWidth = max(0, min(floor(columnsWidth * Self.textColumnShare), columnsWidth - mediaMinimum))
        return (textWidth, max(0, width - Self.columnGap - textWidth))
    }

    // MARK: - Layout and Trait Changes

    /// Measures the page from top to bottom, centering content that fits between the controller's controls.
    override func layoutSubviews() {
        super.layoutSubviews()

        // The scroll view fills the whole page, so content can scroll beneath the controls.
        scrollView.frame = bounds

        // Lay out within the region left uncovered by the controller's bar, footer, and safe area.
        let visibleBounds = bounds.inset(by: contentInsets)

        // The content may use the width inside the side margins; the arrangement decides its final size.
        let availableWidth = max(0, visibleBounds.width - Self.horizontalMargin * 2)
        let width: CGFloat
        let contentHeight: CGFloat

        // Lay out the media beside the text on short screens, or above it in one column otherwise.
        if arrangement == .sideBySide, let mediaView {
            // Text leads and media trails, each centered vertically against the taller column.
            // Right-to-left interfaces mirror the columns along with the text.
            width = min(availableWidth, Self.maximumSideBySideWidth)
            let columns = sideBySideColumns(forWidth: width, mediaView: mediaView)

            // The media chooses its own size within its column, so narrow media isn't stretched.
            // Media taller than the screen makes the page scroll rather than clipping it.
            let availableHeight = max(0, visibleBounds.height - Self.scrollingPadding * 2)
            let media = mediaSize(.sideBySide, fitting: CGSize(width: columns.media, height: availableHeight))
            let text = layoutText(width: columns.text, origin: nil)
            contentHeight = max(text.height, media.height)

            // The text and media sit one gap apart, as wide as the text's longest line and the
            // media are, with the pair centered, so neither column's spare room becomes a gap.
            let groupWidth = text.width + Self.columnGap + media.width
            let groupX = (width - groupWidth) / 2
            let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
            let textX = isRightToLeft ? groupX + media.width + Self.columnGap + text.width - columns.text : groupX
            let mediaX = isRightToLeft ? groupX : groupX + text.width + Self.columnGap

            // Place both columns, each centered vertically against the taller one.
            layoutText(width: columns.text, origin: CGPoint(x: textX, y: (contentHeight - text.height) / 2))
            mediaView.setLayoutFrame(CGRect(x: mediaX, y: (contentHeight - media.height) / 2,
                                            width: media.width, height: media.height))
        } else {
            // Keep the same readable width on phones and tablets, with space on both sides.
            width = min(max(1, appearance.maximumContentWidth), availableWidth)

            // Place any media at the top of the column, reserving its height plus a gap above the text.
            var mediaSpace: CGFloat = 0
            if let mediaView {
                // Media narrower than the column sits at its leading edge, aligned with the text,
                // which keeps it clear of Skip should the page lay out into the navigation row.
                let size = mediaSize(.stacked, fitting: CGSize(width: width, height: 0))
                let mediaX = effectiveUserInterfaceLayoutDirection == .rightToLeft ? width - size.width : 0
                mediaView.setLayoutFrame(CGRect(x: mediaX, y: 0, width: size.width, height: size.height))
                mediaSpace = size.height + 36
            }

            // Lay out the text below the media, and total the column's height.
            contentHeight = mediaSpace + layoutText(width: width, origin: CGPoint(x: 0, y: mediaSpace)).height
        }

        // A tall composition scrolls with padding above and below it, and can always be
        // scrolled fully clear of the controls that overlap the top and bottom of the page.
        let positionRatio = arrangement == .sideBySide && mediaView != nil ? 0.5 : Self.verticalPositionRatio
        let compositionX = visibleBounds.minX + (visibleBounds.width - width) / 2

        // Balanced content can give up some padding on both sides instead of scrolling by only
        // a sliver. Side-by-side columns sit centered; stacked content sits slightly above center.
        let fitsWithoutScrolling = contentHeight + Self.minimumFittingPadding * 2 <= visibleBounds.height
        let padding = fitsWithoutScrolling
            ? min(Self.scrollingPadding, (visibleBounds.height - contentHeight) / 2)
            : Self.scrollingPadding

        // Make the container at least the page's height, and tall enough to scroll the padded content clear.
        let verticalInsets = contentInsets.top + contentInsets.bottom
        var containerHeight = max(bounds.height, contentHeight + padding * 2 + verticalInsets)

        // Place the content within the container's spare height, never nearer the controls than the padding.
        let spareHeight = containerHeight - verticalInsets - contentHeight
        let offset = max(padding, spareHeight * positionRatio)
        var compositionFrame = CGRect(x: compositionX, y: contentInsets.top + offset,
                                      width: width, height: contentHeight)

        // The content never starts above the navigation row's top. Normally that's already true,
        // but a side gutter leaves no button row to give the page breathing room above it.
        // A page that would still scroll may then rise to meet the footer, as long as it stays
        // below that top and clears Back and Skip. Resting element frames keep this decision
        // independent of scrolling and entrance animation.
        if let navigationRow {
            // Lower content that starts above the row's top, growing the container to keep padding below it.
            if compositionFrame.minY < navigationRow.top {
                compositionFrame.origin.y = navigationRow.top
                containerHeight = max(containerHeight, compositionFrame.maxY + contentInsets.bottom + padding)
            }

            // Try resting the content's bottom against the footer's top edge instead.
            var candidate = compositionFrame
            candidate.origin.y = (footerTop ?? visibleBounds.maxY) - contentHeight

            // Fractional view sizes can leave an exact fit just below the limit after subtraction.
            if containerHeight > bounds.height, candidate.minY + 0.001 >= navigationRow.top,
               !elements(at: candidate.origin, intersect: navigationRow.obstacles) {
                compositionFrame = candidate
                containerHeight = bounds.height
            }
        }

        // Size the container to the page's full scrollable height.
        contentContainer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: containerHeight)

        // A resize interrupts a running entrance, but leaves a prepared page hidden until it activates.
        if composition.bounds.size != compositionFrame.size, !entranceAnimators.isEmpty {
            endEntranceAnimation()
        }

        // Apply the content's resting frame, and let the scroll view cover the whole container.
        composition.frame = compositionFrame
        scrollView.contentSize = contentContainer.bounds.size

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

    /// Lays out the heading, descriptions, and options in one column, top to bottom, or only
    /// measures them.
    /// - Parameters:
    ///   - width: The column's width.
    ///   - origin: The column's top-leading corner in the composition, or `nil` to measure the
    ///     column without moving anything.
    /// - Returns: The column's height, and the width its text and options actually use, which is
    ///   narrower than the column when every line of text is shorter than it.
    @discardableResult
    private func layoutText(width: CGFloat, origin: CGPoint?) -> (height: CGFloat, width: CGFloat) {
        // Track the column's running height and the widest line it has used so far.
        var height: CGFloat = 0
        var usedWidth: CGFloat = 0

        // Hidden descriptions contribute neither height nor spacing.
        let labels: [UIView] = [titleView, bodyLabel, captionLabel].filter { !$0.isHidden }
        for (index, label) in labels.enumerated() {
            // Space each label below the one before it.
            if index > 0 {
                height += 16
            }

            // Measure the label, and only move it when laying out rather than measuring.
            let size = label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            let labelHeight = width > 0 ? ceil(size.height) : 0
            if let origin {
                label.setLayoutFrame(CGRect(x: origin.x, y: origin.y + height, width: width, height: labelHeight))
            }
            height += labelHeight
            usedWidth = max(usedWidth, min(width, ceil(size.width)))
        }

        // Follow the text with the full-width option rows, set further apart from the text than each other.
        for (index, row) in optionRows.enumerated() {
            height += index == 0 ? 24 : 12
            let size = row.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            if let origin {
                row.setLayoutFrame(CGRect(x: origin.x, y: origin.y + height, width: width, height: size.height))
            }
            height += size.height
            usedWidth = width
        }

        return (height, usedWidth)
    }

    /// Asks the media for its size the first time it's offered a space in an arrangement. Media
    /// may be narrower than its column; the page then aligns it with the text.
    /// - Parameters:
    ///   - arrangement: Whether the media sits above the text or beside it.
    ///   - space: The column's width, and beside the text, the height available without scrolling.
    /// - Returns: The media's size, with its width capped at the column and invalid values replaced.
    private func mediaSize(_ arrangement: Arrangement, fitting space: CGSize) -> CGSize {
        guard let mediaView, space.width > 0 else { return .zero }

        // Reuse the size the media already chose for this space, if it has been asked before.
        let key = MediaSizeKey(arrangement, fitting: space)
        if let size = mediaSizes[key] {
            return size
        }

        // A bad host sizing result must not introduce an invalid view frame.
        func validWidth(_ width: CGFloat) -> CGFloat {
            width.isFinite && width > 0 ? min(width, space.width) : space.width
        }

        // Beside the text the media picks both dimensions; above it, the media picks a width, then its height.
        let width: CGFloat
        let height: CGFloat
        switch arrangement {
        case .sideBySide:
            let preferred = mediaView.preferredSize(fitting: space)
            width = validWidth(preferred.width)
            height = preferred.height
        case .stacked:
            // Give custom media the same width that its measurement receives.
            width = validWidth(mediaView.preferredWidth(fitting: space.width))
            mediaView.setLayoutFrame(CGRect(x: 0, y: 0, width: width, height: mediaView.bounds.height))
            height = mediaView.preferredHeight(forWidth: width)
        }

        // Round up to whole points, using a fallback height when the media returns an invalid one.
        let size = CGSize(width: ceil(width), height: ceil(height.isFinite ? max(0, height) : 240))

        // Live window resizing offers many widths; only recent ones are worth keeping.
        if mediaSizes.count >= 16 {
            mediaSizes.removeAll()
        }
        mediaSizes[key] = size
        return size
    }

    /// Whether any of the page's elements, with the composition at an origin, would overlap Back
    /// or Skip at the page's resting scroll position.
    /// - Parameters:
    ///   - origin: Where the composition would sit in the page.
    ///   - obstacles: The visible navigation buttons' frames.
    /// - Returns: `true` if an element would sit under a button.
    private func elements(at origin: CGPoint, intersect obstacles: [CGRect]) -> Bool {
        guard !obstacles.isEmpty else { return false }

        // Gather every visible element that could sit beneath a button.
        var elements: [UIView] = [titleView, bodyLabel, captionLabel].filter { !$0.isHidden }
        if let mediaView {
            // Custom media may contain empty margins. Give it the current layout before asking
            // which part is occupied, so those margins don't unnecessarily reserve the whole row.
            mediaView.layoutIfNeeded()
            elements.append(mediaView)
        }
        elements += optionRows

        // Check each element's occupied area against every button.
        return elements.contains { element in
            // Media reports the part it actually draws in; other elements occupy their whole bounds.
            let occupiedBounds: CGRect
            if let mediaView, element === mediaView {
                occupiedBounds = mediaView.contentBounds
            } else {
                occupiedBounds = element.bounds
            }

            // Translate local content bounds to the resting position. Using bounds and center
            // keeps an entrance transform from changing the overlap decision.
            let frame = occupiedBounds.offsetBy(dx: origin.x + element.center.x - element.bounds.midX,
                                                dy: origin.y + element.center.y - element.bounds.midY)
            return obstacles.contains { $0.intersects(frame) }
        }
    }

    /// Refreshes text and media sizing when the user's preferred text size changes.
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            configureText()
            mediaSizes.removeAll()
            setNeedsLayout()
        }
    }

    // MARK: - Page Lifecycle

    /// Activates the media once the controller has settled on this visible page.
    /// - Parameter animatingEntrance: Whether the flow has granted this page its one-time entrance animation.
    /// - Returns: How long the entrance animation will run, or zero if it isn't playing.
    @discardableResult
    func activate(animatingEntrance: Bool) -> TimeInterval {
        guard !isActive else {
            return 0
        }

        // Mark the page active and let its media start.
        isActive = true
        mediaView?.didBecomeActive()

        // A prepared page must always end up visible, even if it no longer animates.
        if animatingEntrance, let entrance = pendingEntrance {
            return animateEntrance(entrance)
        }
        endEntranceAnimation()
        return 0
    }

    /// Ends the entrance effect and tells active media that this page is no longer active.
    func deactivate() {
        // Leave the page fully visible, even if it is already inactive.
        endEntranceAnimation()

        guard isActive else {
            return
        }

        // Mark the page inactive and let its media stop.
        isActive = false
        mediaView?.didResignActive()
    }

    // MARK: - View Configuration

    /// Creates a vertically centered composition that can grow into scrollable content.
    private func configureLayout() {
        // Keep the page's vertical scrolling independent of the outer horizontal pager.
        scrollView.alwaysBounceVertical = false
        scrollView.isDirectionalLockEnabled = true
        scrollView.showsHorizontalScrollIndicator = false
        scrollView.contentInsetAdjustmentBehavior = .never

        // The indicator insets already include the safe area, so UIKit mustn't add it a second time.
        scrollView.automaticallyAdjustsScrollIndicatorInsets = false

        // Identify the scroll view for UI tests, and watch it to report scrolling to the controller.
        scrollView.accessibilityIdentifier = "welcome.content.\(page.id.rawValue)"
        scrollView.delegate = self
        addSubview(scrollView)

        // Separate the scrollable area from the content's preferred width and height.
        scrollView.addSubview(contentContainer)

        // Only the page assigns these frames; custom media can still resize its own children.
        composition.autoresizesSubviews = false
        contentContainer.addSubview(composition)
        composition.addSubview(titleView)
        composition.addSubview(bodyLabel)
        composition.addSubview(captionLabel)
    }

    /// Applies the configured text using fonts scaled from the original appearance values.
    private func configureText() {
        // Allow every label to grow vertically at larger accessibility text sizes.
        for label in [bodyLabel, captionLabel] {
            label.numberOfLines = 0
            label.lineBreakMode = .byWordWrapping
            label.adjustsFontForContentSizeCategory = true
        }

        // The heading always uses the large-title scale, with one label for each of its lines.
        let titleFont = UIFontMetrics(forTextStyle: .largeTitle).scaledFont(
            for: appearance.titleFont,
            compatibleWith: traitCollection
        )
        titleView.setText(
            scaledText(page.title, font: appearance.titleFont, style: .largeTitle),
            font: titleFont,
            color: appearance.titleColor
        )

        // Identify the heading and each of its lines for UI tests.
        titleView.accessibilityIdentifier = "welcome.title.\(page.id.rawValue)"
        for (index, label) in titleView.lineLabels.enumerated() {
            label.accessibilityIdentifier = "welcome.title.\(page.id.rawValue).\(index)"
        }

        // Optional descriptions disappear from the composition when no text was supplied.
        configure(
            bodyLabel,
            text: page.body,
            font: appearance.bodyFont,
            color: appearance.bodyColor,
            style: .body
        )

        configure(
            captionLabel,
            text: page.caption,
            font: appearance.captionFont,
            color: appearance.captionColor,
            style: .footnote
        )
    }

    /// Configures a plain or attributed description while preserving the host's text attributes.
    /// - Parameters:
    ///   - label: The label receiving the text.
    ///   - text: The original content, or `nil` to hide the label.
    ///   - font: The base font used for plain text and attributed ranges without a font.
    ///   - color: The label's fallback text color.
    ///   - style: The Dynamic Type scaling curve to apply.
    private func configure(
        _ label: UILabel,
        text: WelcomeText?,
        font: UIFont,
        color: UIColor,
        style: UIFont.TextStyle
    ) {
        // Hide the label when there is no text, and apply the fallback color.
        label.isHidden = text == nil
        label.textColor = color

        // Scale the base font for the current text size.
        let metrics = UIFontMetrics(forTextStyle: style)
        label.font = metrics.scaledFont(for: font, compatibleWith: traitCollection)

        // Assign the text, clearing any attributed text that would otherwise override plain text.
        switch text {
        case .plain(let string):
            label.attributedText = nil
            label.text = string

        case .attributed:
            label.attributedText = text.map { scaledText($0, font: font, style: style) }

        case nil:
            label.text = nil
        }
    }

    /// Converts page text to attributed text with every font scaled for Dynamic Type.
    /// - Parameters:
    ///   - text: The original content.
    ///   - font: The base font for ranges without a font of their own.
    ///   - style: The Dynamic Type scaling curve to apply.
    /// - Returns: Plain text without attributes, so the label's font and color apply, or
    ///   attributed text whose fonts are scaled from their original sizes.
    private func scaledText(_ text: WelcomeText, font: UIFont, style: UIFont.TextStyle) -> NSAttributedString {
        switch text {
        case .plain(let string):
            return NSAttributedString(string: string)

        case .attributed(let attributed):
            // Preserve emphasis and paragraph attributes, scaling each supplied font
            // from the original configuration rather than repeatedly scaling a label.
            let metrics = UIFontMetrics(forTextStyle: style)
            let result = NSMutableAttributedString(attributedString: attributed)
            attributed.enumerateAttribute(
                .font,
                in: NSRange(location: 0, length: attributed.length)
            ) { value, range, _ in
                result.addAttribute(
                    .font,
                    value: metrics.scaledFont(for: value as? UIFont ?? font, compatibleWith: traitCollection),
                    range: range
                )
            }
            return result
        }
    }

    // MARK: - Welcome Entrance Animation

    /// Hides, blurs, and lowers the page's elements, ready for the entrance to reveal them.
    /// - Parameter entrance: The entrance to play when the page activates.
    private func prepareEntrance(_ entrance: WelcomeEntrance) {
        // VoiceOver focuses the heading as the page settles, which fails while it's transparent.
        guard !UIAccessibility.isVoiceOverRunning else {
            return
        }

        // Remember the entrance to play on activation, and whether it may use motion.
        pendingEntrance = entrance
        let reducesMotion = UIAccessibility.isReduceMotionEnabled

        // Each element starts transparent and, unless motion is reduced, blurred and below its resting place.
        entranceElements = entranceElementViews()
        for element in entranceElements {
            element.alpha = 0
            element.transform = reducesMotion ? .identity : CGAffineTransform(translationX: 0, y: entrance.travel)
            if entrance.blurRadius > 0, !reducesMotion {
                element.prepareEntranceBlur(radius: entrance.blurRadius)
            }
        }
    }

    /// Fades and sharpens each element over its duration while a longer spring raises it
    /// into place, in reading order.
    /// Reduce Motion replaces this with a short fade of every element together.
    /// - Parameter entrance: The timing and travel of the animation.
    /// - Returns: How long the fades run, from the first element starting to the last becoming
    ///   legible. The rises settle shortly after, and the footer follows the fades.
    private func animateEntrance(_ entrance: WelcomeEntrance) -> TimeInterval {
        // Consume the prepared entrance so it plays only once.
        pendingEntrance = nil

        guard !UIAccessibility.isVoiceOverRunning, !entranceElements.isEmpty else {
            endEntranceAnimation()
            return 0
        }

        // Finish layout so every element animates toward its final position.
        layoutIfNeeded()

        // Reduce Motion shortens the fade and starts every element together; the span covers all fades.
        let reducesMotion = UIAccessibility.isReduceMotionEnabled
        let duration = reducesMotion ? min(entrance.duration, 0.4) : max(0, entrance.duration)
        let stagger = reducesMotion ? 0 : max(0, entrance.stagger)
        let span = duration + stagger * Double(entranceElements.count - 1)

        for (index, element) in entranceElements.enumerated() {
            // Start each element a little after the one before it, in reading order.
            let delay = Double(index) * stagger

            // A linear fade brings legibility at an even pace. With motion reduced it is the whole animation.
            let fade = UIViewPropertyAnimator(duration: duration, curve: .linear) {
                element.alpha = 1
            }
            fade.startAnimation(afterDelay: delay)
            entranceAnimators.append(fade)

            // The blur clears over the same linear span, so legibility arrives as one change.
            element.clearEntranceBlur(over: duration, after: delay)

            // The rise is a spring that outlasts the fade, so the element is still drifting
            // into place after it has become legible.
            guard !reducesMotion else { continue }
            let rise = UIViewPropertyAnimator(duration: duration * Self.entranceRiseMultiplier,
                                              dampingRatio: 1) {
                element.transform = .identity
            }
            rise.startAnimation(afterDelay: delay)
            entranceAnimators.append(rise)
        }

        // Tidy up once every animation has finished on its own. Each blur clears within its
        // element's fade, so it is finished by the time the fades complete.
        var remaining = entranceAnimators.count
        for animator in entranceAnimators {
            animator.addCompletion { [weak self] _ in
                remaining -= 1
                if remaining == 0 {
                    self?.endEntranceAnimation()
                }
            }
        }

        return span
    }

    /// Removes any transient entrance state and restores every element to its resting appearance.
    private func endEntranceAnimation() {
        // Discard any entrance that hasn't started, so it can no longer play.
        pendingEntrance = nil

        // Stopped animators leave their views where they are, so restore them below.
        for animator in entranceAnimators where animator.state == .active {
            animator.stopAnimation(true)
        }
        entranceAnimators.removeAll()

        // Return every element to its resting appearance, then stop tracking them.
        for element in entranceElements {
            element.alpha = 1
            element.transform = .identity
            element.removeEntranceBlur()
        }
        entranceElements.removeAll()
    }

    /// The page's visible elements in the order they arrive: media, each title line,
    /// the body and caption, then each option.
    /// - Returns: The views to animate.
    private func entranceElementViews() -> [UIView] {
        var views: [UIView] = []
        if let mediaView {
            views.append(mediaView)
        }
        views += titleView.lineLabels
        views += [bodyLabel, captionLabel].filter { !$0.isHidden }
        views += optionRows
        return views
    }
}

// MARK: - Scroll View Delegate

extension WelcomePageContentView: UIScrollViewDelegate {

    /// Reports vertical scrolling, which moves the content relative to the footer.
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        onContentPositionChange?()
    }
}
