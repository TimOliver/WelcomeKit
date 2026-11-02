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

    /// The usual space between the content and each side of the visible region. The controller aligns
    /// the controls beneath the content with it. Roomy sheets use wider `margins`.
    nonisolated static let horizontalMargin: CGFloat = 32

    /// The share of the spare vertical space placed above content that fits without scrolling.
    /// Less than half places the content slightly above center, where it looks balanced.
    private static let verticalPositionRatio: CGFloat = 1 / 3

    /// The usual space above and below content tall enough to scroll. Roomy sheets use taller `margins`.
    nonisolated static let scrollingPadding: CGFloat = 24

    /// The least space above and below content that fits without scrolling. It avoids scrolling
    /// by only a few points when content nearly fits.
    private static let minimumFittingPadding: CGFloat = 8

    /// The least space between the media and text when they sit in one column. Short screens,
    /// like iPhone Duo's outer display, need it this snug for the page to fit without scrolling.
    static let minimumMediaTextGap: CGFloat = 24

    /// The most space between the media and text when they sit in one column. Pages with spare
    /// height, like those in a sheet on iPad, grow the gap toward this so the media can breathe.
    static let maximumMediaTextGap: CGFloat = 32

    /// The space between the text and media columns when they sit side by side.
    private static let columnGap: CGFloat = 40

    /// The text column's share of the width when the columns sit side by side.
    private static let textColumnShare: CGFloat = 0.55

    /// The narrowest the text column becomes when media beside it needs more than its share.
    private static let minimumTextColumnWidth: CGFloat = 240

    /// The widest the two columns grow together, so they don't drift apart on large screens.
    static let maximumSideBySideWidth: CGFloat = 980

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

    /// The space this page keeps around its content. The controller chooses it for its presentation,
    /// and measures the sheet with the same margins.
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
        let contentFrame = contentContainer.convert(composition.frame, to: self)

        // Compare the content's top with a top bar, or its bottom with the footer or bottom inset.
        if let headerBottom = geometry.headerBottom {
            return headerBottom - contentFrame.minY
        }
        return contentFrame.maxY - (geometry.footerTop ?? bounds.height - geometry.contentInsets.bottom)
    }

    /// The element the controller should focus after settling on this page.
    var headingAccessibilityElement: Any? {
        titleView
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
            let view = media.makeView(appearance: appearance)
            mediaView = view
            composition.insertSubview(view, at: 0)

            // Let the media hide what its entrance will reveal, so the page isn't fully drawn
            // while it's swiped into view. VoiceOver skips the entrance, as it does the page's.
            if !UIAccessibility.isVoiceOverRunning {
                view.prepareForEntrance()
                hasPendingMediaEntrance = true
            }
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
            entranceAnimator.prepare(entrance, elements: entranceElementViews())
        }
    }

    /// Page views require their page and selection callback at initialization.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(page:appearance:onSelectionChanged:)")
    }

    // MARK: - Measurement

    /// The height the page's media and text need in an arrangement, laid out exactly as the page
    /// would at that width. The controller uses it to size a sheet to the flow's tallest page.
    /// Measure after a trait change has reached the page, since its labels scale text for their own traits.
    /// - Parameters:
    ///   - availableWidth: The width inside the page's side margins.
    ///   - arrangement: The arrangement the controller chose. Pages without media stay stacked.
    /// - Returns: The content's height, without the padding the page keeps around it.
    func fittingHeight(forAvailableWidth availableWidth: CGFloat, arrangement: Arrangement) -> CGFloat {
        // Measuring media beside the text never limits its height, since the sheet grows to fit it.
        // Stacked media is measured at its roomiest gap, for the same reason; the page narrows the
        // gap again should the sheet end up shorter than this.
        let arrangement = resolved(arrangement)
        return layoutComposition(arrangement, width: compositionWidth(arrangement, availableWidth: availableWidth),
                                 mediaHeightLimit: .greatestFiniteMagnitude,
                                 mediaTextGap: Self.maximumMediaTextGap, applying: false)
    }

    /// The arrangement this page actually uses. Pages without media stay stacked.
    private func resolved(_ arrangement: Arrangement) -> Arrangement {
        mediaView == nil ? .stacked : arrangement
    }

    /// The composition's width in an arrangement.
    /// - Parameters:
    ///   - arrangement: A resolved arrangement.
    ///   - availableWidth: The width inside the page's side margins.
    /// - Returns: The readable column width when stacked, or both columns' width side by side.
    private func compositionWidth(_ arrangement: Arrangement, availableWidth: CGFloat) -> CGFloat {
        switch arrangement {
        case .sideBySide:
            // The columns grow together only so far, so they don't drift apart on large screens.
            return min(availableWidth, Self.maximumSideBySideWidth)
        case .stacked:
            // Keep the same readable width on phones and tablets, with space on both sides.
            return min(max(1, appearance.maximumContentWidth), availableWidth)
        }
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
        let contentInsets = geometry.contentInsets
        let visibleBounds = bounds.inset(by: contentInsets)

        // Lay out the media beside the text on short screens, or above it in one column otherwise,
        // using the width inside the side margins. Media beside the text that's taller than the
        // screen makes the page scroll rather than clipping it.
        let arrangement = resolved(self.arrangement)
        let width = compositionWidth(arrangement, availableWidth: max(0, visibleBounds.width - margins.horizontal * 2))
        let mediaHeightLimit = max(0, visibleBounds.height - margins.vertical * 2)

        // Stacked media and text sit at their snuggest gap on short screens, and further apart as
        // the page has height to spare beyond its usual padding. The gap only takes room the page
        // would otherwise leave empty, so it never makes the page scroll or eat into its padding.
        var mediaTextGap = Self.minimumMediaTextGap
        if arrangement == .stacked, mediaView != nil {
            let snugHeight = layoutComposition(arrangement, width: width, mediaHeightLimit: mediaHeightLimit,
                                               mediaTextGap: mediaTextGap, applying: false)
            let spareHeight = max(0, mediaHeightLimit - snugHeight)
            mediaTextGap += min(spareHeight, Self.maximumMediaTextGap - Self.minimumMediaTextGap)
        }

        let contentHeight = layoutComposition(arrangement, width: width, mediaHeightLimit: mediaHeightLimit,
                                              mediaTextGap: mediaTextGap, applying: true)

        // A tall composition scrolls with padding above and below it, and can always be
        // scrolled fully clear of the controls that overlap the top and bottom of the page.
        let positionRatio = arrangement == .sideBySide ? 0.5 : Self.verticalPositionRatio
        let compositionX = visibleBounds.minX + (visibleBounds.width - width) / 2

        // Balanced content can give up some padding on both sides instead of scrolling by only
        // a sliver. Side-by-side columns sit centered; stacked content sits slightly above center.
        let fitsWithoutScrolling = contentHeight + Self.minimumFittingPadding * 2 <= visibleBounds.height
        let padding = fitsWithoutScrolling
            ? min(margins.vertical, (visibleBounds.height - contentHeight) / 2)
            : margins.vertical

        // Make the container at least the page's height, and tall enough to scroll the padded content clear.
        let verticalInsets = contentInsets.top + contentInsets.bottom
        var containerHeight = max(bounds.height, contentHeight + padding * 2 + verticalInsets)

        // Place the content within the container's spare height, never nearer the controls than the padding.
        let spareHeight = containerHeight - verticalInsets - contentHeight
        let offset = max(padding, spareHeight * positionRatio)
        var compositionFrame = CGRect(x: compositionX, y: contentInsets.top + offset,
                                      width: width, height: contentHeight)

        // A page beneath a navigation row may move up into it rather than scroll.
        if let navigationRow = geometry.navigationRow {
            (compositionFrame, containerHeight) = position(compositionFrame, containerHeight: containerHeight,
                                                           below: navigationRow, padding: padding)
        }

        // Size the container to the page's full scrollable height.
        contentContainer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: containerHeight)

        // A resize interrupts a running entrance, but leaves a prepared page hidden until it activates.
        if composition.bounds.size != compositionFrame.size, entranceAnimator.isAnimating {
            entranceAnimator.finish()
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

    /// Keeps the content below the navigation row's top, and lets a page that would scroll rise
    /// into the row instead, as long as its elements clear the visible Back and Skip buttons.
    ///
    /// Normally the content is already below the row, but a side gutter leaves no button row to
    /// give the page breathing room above it. Resting element frames keep this decision
    /// independent of scrolling and entrance animation.
    /// - Parameters:
    ///   - frame: The composition's balanced frame.
    ///   - containerHeight: The scrollable height that frame needs.
    ///   - row: The navigation row above the page.
    ///   - padding: The space the page keeps between its content and the controls.
    /// - Returns: The composition's final frame, and the scrollable height it needs.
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
              !elements(at: candidate.origin, intersect: row.obstacles) else {
            return (frame, containerHeight)
        }

        // The page now fits without scrolling.
        return (candidate, bounds.height)
    }

    /// Lays out the media and text in an arrangement, or only measures them, so the page and the
    /// sheet measuring it always agree.
    /// - Parameters:
    ///   - arrangement: A resolved arrangement.
    ///   - width: The composition's width.
    ///   - mediaHeightLimit: The most height media beside the text may take.
    ///   - mediaTextGap: The space between media and the text below it when stacked.
    ///   - applying: Whether to move the views, rather than only measure them.
    /// - Returns: The composition's height.
    @discardableResult
    private func layoutComposition(_ arrangement: Arrangement, width: CGFloat, mediaHeightLimit: CGFloat,
                                   mediaTextGap: CGFloat, applying: Bool) -> CGFloat {
        // Frames are placed left to right, then mirrored within the composition for right-to-left.
        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        let compositionBounds = CGRect(x: 0, y: 0, width: width, height: 0)

        guard arrangement == .sideBySide, let mediaView else {
            // Place any media at the top of the column, reserving its height plus a gap above the text.
            var mediaSpace: CGFloat = 0
            if let mediaView {
                // Media narrower than the column sits at its leading edge, aligned with the text,
                // which keeps it clear of Skip should the page lay out into the navigation row.
                let size = mediaSize(.aboveText, fitting: CGSize(width: width, height: .greatestFiniteMagnitude))
                if applying {
                    mediaView.setLayoutFrame(CGRect(origin: .zero, size: size)
                        .mirrored(in: compositionBounds, when: isRightToLeft))
                }
                mediaSpace = size.height + mediaTextGap
            }

            // Lay out the text below the media, and total the column's height.
            let textOrigin = applying ? CGPoint(x: 0, y: mediaSpace) : nil
            return mediaSpace + layoutText(width: width, origin: textOrigin).height
        }

        // Text leads and media trails, each centered vertically against the taller column.
        // The media chooses its own size within its column, so narrow media isn't stretched.
        // Measure the text and media in their own columns, and use whichever is taller.
        let columns = sideBySideColumns(forWidth: width, mediaView: mediaView)
        let media = mediaSize(.besideText, fitting: CGSize(width: columns.media, height: mediaHeightLimit))
        let text = layoutText(width: columns.text, origin: nil)
        let height = max(text.height, media.height)
        guard applying else { return height }

        // The text and media sit one gap apart, as wide as the text's longest line and the
        // media are, with the pair centered, so neither column's spare room becomes a gap.
        let groupX = (width - (text.width + Self.columnGap + media.width)) / 2
        let textFrame = CGRect(x: groupX, y: (height - text.height) / 2,
                               width: columns.text, height: text.height)
        let mediaFrame = CGRect(x: groupX + text.width + Self.columnGap, y: (height - media.height) / 2,
                                width: media.width, height: media.height)

        // Place both columns, mirroring them along with the text for right-to-left.
        layoutText(width: columns.text, origin: textFrame.mirrored(in: compositionBounds, when: isRightToLeft).origin)
        mediaView.setLayoutFrame(mediaFrame.mirrored(in: compositionBounds, when: isRightToLeft))
        return height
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
        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft

        // Hidden descriptions contribute neither height nor spacing.
        let labels: [UIView] = [titleView, bodyLabel, captionLabel].filter { !$0.isHidden }
        for (index, label) in labels.enumerated() {
            // Space each label below the one before it. The description sits a little closer to
            // the title it explains than the caption does to the description.
            if index > 0 {
                height += labels[index - 1] === titleView ? 12 : 16
            }

            // The page may hold its body narrower than the column, against the column's leading edge.
            var labelWidth = width
            if label === bodyLabel, let maximumBodyWidth = page.maximumBodyWidth {
                labelWidth = min(width, max(0, maximumBodyWidth))
            }

            // Measure the label, and only move it when laying out rather than measuring.
            let size = label.sizeThatFits(CGSize(width: labelWidth, height: .greatestFiniteMagnitude))
            let labelHeight = labelWidth > 0 ? ceil(size.height) : 0
            if let origin {
                let labelX = isRightToLeft ? origin.x + width - labelWidth : origin.x
                label.setLayoutFrame(CGRect(x: labelX, y: origin.y + height, width: labelWidth, height: labelHeight))
            }
            height += labelHeight
            usedWidth = max(usedWidth, min(labelWidth, ceil(size.width)))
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

    /// Asks the media for its size in the space it's offered. Measuring leaves the media's frame
    /// alone, so the controller can measure pages for the sheet at any time. Media may be narrower
    /// than its column; the page then aligns it with the text.
    /// - Parameters:
    ///   - placement: Whether the media sits above the text or beside it.
    ///   - space: The column's width, and beside the text, the height available without scrolling.
    /// - Returns: The media's size, with its width capped at the column and invalid values replaced.
    private func mediaSize(_ placement: WelcomeMediaPlacement, fitting space: CGSize) -> CGSize {
        guard let mediaView, space.width > 0 else { return .zero }
        let preferred = mediaView.preferredSize(fitting: space, placement: placement)

        // A bad host sizing result must not introduce an invalid view frame.
        let width = preferred.width.isFinite && preferred.width > 0 ? min(preferred.width, space.width) : space.width

        // Round up to whole points, using a fallback height when the media returns an invalid one.
        return CGSize(width: ceil(width), height: ceil(preferred.height.isFinite ? max(0, preferred.height) : 240))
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

        // Ask each element whether a button would cover its content at this resting position.
        return elements.contains { element in
            // Translate the button into the element's local coordinates. Using bounds and center
            // keeps the page's entrance transform from changing the overlap decision.
            let x = origin.x + element.center.x - element.bounds.midX
            let y = origin.y + element.center.y - element.bounds.midY
            return obstacles.contains { obstacle in
                let localRect = obstacle.offsetBy(dx: -x, dy: -y)
                if let mediaView, element === mediaView {
                    return mediaView.contentIntersects(localRect)
                }
                return element.bounds.intersects(localRect)
            }
        }
    }

    /// Refreshes text and media sizing when the user's preferred text size changes.
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            configureText()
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
        var entranceDuration: TimeInterval = 0
        if animatingEntrance {
            entranceDuration = entranceAnimator.start(in: self)
        } else {
            entranceAnimator.finish()
        }

        // The controller usually reveals the media as the page arrives. Settling reveals it if
        // that hasn't happened yet, such as on the first page, whose media is the first element
        // of the page's entrance, so both begin together.
        revealMedia()
        return entranceDuration
    }

    /// Plays the media's prepared entrance, once, with its layout current. The controller calls
    /// this as the page comes into view, before it settles, and activation calls it otherwise.
    func revealMedia() {
        guard hasPendingMediaEntrance, let mediaView else { return }
        hasPendingMediaEntrance = false

        // The media was hidden when it was created, so it must be revealed even if VoiceOver
        // has started since; without movement, so the reveal is brief.
        layoutIfNeeded()
        let reducingMotion = UIAccessibility.isReduceMotionEnabled || UIAccessibility.isVoiceOverRunning
        mediaView.playEntrance(reducingMotion: reducingMotion)
    }

    /// Ends the entrance effect and tells active media that this page is no longer active.
    func deactivate() {
        // Leave the page fully visible, even if it is already inactive.
        entranceAnimator.finish()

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

    // MARK: - Entrance Elements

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
