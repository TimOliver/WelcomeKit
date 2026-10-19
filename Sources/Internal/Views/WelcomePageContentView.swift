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

    /// Option controls indexed by identifier so the controller can restore their selections.
    private var optionRows: [WelcomeOption.ID: WelcomeOptionRow] = [:]

    /// The custom media view created for this page, if one was supplied.
    private var mediaView: (any WelcomeMediaView)?

    // MARK: - Layout Constants

    /// The space between the content and each side of the visible region. The controller aligns
    /// the controls beneath the content with it.
    static let horizontalMargin: CGFloat = 32

    /// The share of the spare vertical space placed above content that fits without scrolling.
    /// Less than half places the content slightly above center, where it looks balanced.
    private static let verticalPositionRatio: CGFloat = 1 / 3

    /// The minimum space above and below content tall enough to scroll.
    private static let scrollingPadding: CGFloat = 24

    /// The least space above and below content that fits without scrolling, which it may shrink
    /// to rather than scroll by only a few points.
    private static let minimumFittingPadding: CGFloat = 8

    /// The space between the text and media columns when they sit side by side.
    private static let columnGap: CGFloat = 40

    /// The text column's share of the width when the columns sit side by side.
    private static let textColumnShare: CGFloat = 0.55

    /// The narrowest the text column becomes when media beside it needs more than its share.
    private static let minimumTextColumnWidth: CGFloat = 240

    /// The widest the two columns grow together, so they don't drift apart on large screens.
    private static let maximumSideBySideWidth: CGFloat = 980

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
            lastMediaWidth = -1
            lastSideBySideFitting = nil
            setNeedsLayout()
        }
    }

    // MARK: - Layout and Presentation State

    /// The height returned by the host for the most recently measured media width.
    private var mediaHeight: CGFloat = 240

    /// The width used for the last media measurement; a negative value requests a new measurement.
    private var lastMediaWidth: CGFloat = -1

    /// The size the media chose beside the text, for the space it was last offered.
    private var sideBySideMediaSize: CGSize = .zero

    /// The space last offered to the media beside the text; `nil` requests a new measurement.
    private var lastSideBySideFitting: CGSize?

    /// Whether the controller has activated this page's media lifecycle.
    /// The controller reads this to reactivate a page whose cell was reloaded.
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

    /// How far the page's content extends beneath the footer at the current scroll position,
    /// in points. Negative while the content ends above the footer, and zero before layout.
    var contentDepthBeneathFooter: CGFloat {
        guard bounds.height > 0 else { return 0 }
        let contentBottom = contentContainer.convert(composition.frame, to: self).maxY
        return contentBottom - (bounds.height - contentInsets.bottom)
    }

    /// The element the controller should focus after settling on this page.
    var headingAccessibilityElement: Any? {
        titleView
    }

    /// The edges of the page covered by the controller's navigation bar, footer, and safe area.
    /// The page fills its whole cell, but positions and scrolls its content clear of these regions.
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
        self.page = page
        self.appearance = appearance
        super.init(frame: .zero)

        // Build the shared text and scrolling layout before adding the page's media and options.
        backgroundColor = appearance.backgroundColor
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
            optionRows[option.id] = row
            composition.addSubview(row)
        }

        if let entrance {
            prepareEntrance(entrance)
        }
    }

    /// Page views require their page and selection callback at initialization.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(page:appearance:onSelectionChanged:)")
    }

    // MARK: - Layout and Trait Changes

    /// Measures the page from top to bottom, centering content that fits between the controller's controls.
    override func layoutSubviews() {
        super.layoutSubviews()

        scrollView.frame = bounds

        // Lay out within the region left uncovered by the controller's bar, footer, and safe area.
        let visibleBounds = bounds.inset(by: contentInsets)

        let availableWidth = max(0, visibleBounds.width - Self.horizontalMargin * 2)
        let width: CGFloat
        let contentHeight: CGFloat

        if arrangement == .sideBySide, let mediaView {
            // Text leads and media trails, each centered vertically against the taller column.
            // Right-to-left interfaces mirror the columns along with the text.
            width = min(availableWidth, Self.maximumSideBySideWidth)

            // Media that compresses poorly can claim more than its usual share, but the text
            // keeps a readable width.
            let columnsWidth = max(0, width - Self.columnGap)
            let mediaMinimum = min(mediaView.minimumWidthBesideText, columnsWidth - Self.minimumTextColumnWidth)
            let textWidth = max(0, min(floor(columnsWidth * Self.textColumnShare), columnsWidth - mediaMinimum))
            let mediaColumnWidth = max(0, width - Self.columnGap - textWidth)
            let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
            let textX = isRightToLeft ? width - textWidth : 0
            let mediaColumnX = isRightToLeft ? 0 : textWidth + Self.columnGap

            // The media chooses its own size within its column, so narrow media isn't stretched.
            // Media taller than the screen makes the page scroll rather than clipping it.
            let availableHeight = max(0, visibleBounds.height - Self.scrollingPadding * 2)
            let mediaSize = updateSideBySideMediaSize(fitting: CGSize(width: mediaColumnWidth,
                                                                     height: availableHeight))
            let textHeight = layoutText(width: textWidth, origin: .zero)
            contentHeight = max(textHeight, mediaSize.height)

            layoutText(width: textWidth, origin: CGPoint(x: textX, y: (contentHeight - textHeight) / 2))
            mediaView.setLayoutFrame(CGRect(x: mediaColumnX + (mediaColumnWidth - mediaSize.width) / 2,
                                            y: (contentHeight - mediaSize.height) / 2,
                                            width: mediaSize.width, height: mediaSize.height))
        } else {
            // Keep the same readable width on phones and tablets, with space on both sides.
            width = min(max(1, appearance.maximumContentWidth), availableWidth)
            var mediaSpace: CGFloat = 0
            if let mediaView {
                updateMediaHeight(forWidth: width)
                mediaView.setLayoutFrame(CGRect(x: 0, y: 0, width: width, height: mediaHeight))
                mediaSpace = mediaHeight + 36
            }
            contentHeight = mediaSpace + layoutText(width: width, origin: CGPoint(x: 0, y: mediaSpace))
        }

        // A tall composition scrolls with padding above and below it, and can always be
        // scrolled fully clear of the controls that overlap the top and bottom of the page.
        // Content that fits with a smaller margin gives up some padding instead, so it never
        // scrolls by only a sliver.
        let verticalInsets = contentInsets.top + contentInsets.bottom
        let fitsWithoutScrolling = contentHeight + Self.minimumFittingPadding * 2 <= visibleBounds.height
        let padding = fitsWithoutScrolling
            ? min(Self.scrollingPadding, (visibleBounds.height - contentHeight) / 2)
            : Self.scrollingPadding
        let containerHeight = max(bounds.height, contentHeight + padding * 2 + verticalInsets)
        contentContainer.frame = CGRect(x: 0, y: 0, width: bounds.width, height: containerHeight)

        // Shorter content sits above center, without coming closer to the top than scrolling content.
        // Side by side, the columns already fill the short screen's width, so they sit centered.
        let spareHeight = containerHeight - verticalInsets - contentHeight
        let positionRatio = arrangement == .sideBySide && mediaView != nil ? 0.5 : Self.verticalPositionRatio
        let compositionFrame = CGRect(
            x: visibleBounds.minX + (visibleBounds.width - width) / 2,
            y: contentInsets.top + max(padding, spareHeight * positionRatio),
            width: width,
            height: contentHeight
        )

        // A resize interrupts a running entrance, but leaves a prepared page hidden until it activates.
        if composition.bounds.size != compositionFrame.size, !entranceAnimators.isEmpty {
            endEntranceAnimation()
        }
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

    /// Lays out the heading, descriptions, and options in one column, top to bottom.
    /// - Parameters:
    ///   - width: The column's width.
    ///   - origin: The column's top-leading corner in the composition.
    /// - Returns: The column's height.
    @discardableResult
    private func layoutText(width: CGFloat, origin: CGPoint) -> CGFloat {
        var height: CGFloat = 0

        // Hidden descriptions contribute neither height nor spacing.
        let labels: [UIView] = [titleView, bodyLabel, captionLabel].filter { !$0.isHidden }
        for (index, label) in labels.enumerated() {
            if index > 0 {
                height += 16
            }

            let size = label.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            let labelHeight = width > 0 ? ceil(size.height) : 0
            label.setLayoutFrame(CGRect(x: origin.x, y: origin.y + height, width: width, height: labelHeight))
            height += labelHeight
        }

        // Read the configuration's order rather than the dictionary's iteration order.
        for (index, option) in page.options.enumerated() {
            guard let row = optionRows[option.id] else {
                continue
            }

            height += index == 0 ? 24 : 12
            let size = row.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            row.setLayoutFrame(CGRect(x: origin.x, y: origin.y + height, width: width, height: size.height))
            height += size.height
        }
        return height
    }

    /// Asks the media view for its size beside the text only when the space it's offered changes.
    /// - Parameter fitting: The media column's width and the height available without scrolling.
    /// - Returns: The media's size, with its width capped at the column and invalid values replaced.
    private func updateSideBySideMediaSize(fitting: CGSize) -> CGSize {
        guard let mediaView, fitting.width > 0 else { return .zero }

        // Ignore minor changes that would repeat the same measurement.
        if let last = lastSideBySideFitting,
           abs(last.width - fitting.width) <= 0.5, abs(last.height - fitting.height) <= 0.5 {
            return sideBySideMediaSize
        }
        lastSideBySideFitting = fitting

        // A bad host sizing result must not introduce an invalid view frame.
        let preferred = mediaView.preferredSize(fitting: fitting)
        let width = preferred.width.isFinite && preferred.width > 0 ? min(preferred.width, fitting.width) : fitting.width
        let height = preferred.height.isFinite ? max(0, preferred.height) : 240
        sideBySideMediaSize = CGSize(width: ceil(width), height: ceil(height))
        return sideBySideMediaSize
    }

    /// Asks the media view for a new height only when its available width has changed.
    /// - Parameter width: The width the media view will receive in the page composition.
    private func updateMediaHeight(forWidth width: CGFloat) {
        guard let mediaView else {
            return
        }

        // Ignore unlaid-out widths and minor changes that would repeat the same measurement.
        guard width > 0, abs(width - lastMediaWidth) > 0.5 else {
            return
        }

        lastMediaWidth = width

        // Give custom media the same width that its measurement receives.
        mediaView.setLayoutFrame(CGRect(x: 0, y: 0, width: width, height: mediaHeight))
        let preferredHeight = mediaView.preferredHeight(forWidth: width)

        // A bad host sizing result must not introduce an invalid view frame.
        mediaHeight = preferredHeight.isFinite ? max(0, preferredHeight) : 240
    }

    /// Refreshes text and media sizing when the user's preferred text size changes.
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)

        if previousTraitCollection?.preferredContentSizeCategory != traitCollection.preferredContentSizeCategory {
            configureText()
            lastMediaWidth = -1
            lastSideBySideFitting = nil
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
        endEntranceAnimation()

        guard isActive else {
            return
        }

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
        label.isHidden = text == nil
        label.textColor = color

        let metrics = UIFontMetrics(forTextStyle: style)
        label.font = metrics.scaledFont(for: font, compatibleWith: traitCollection)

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
        pendingEntrance = nil

        guard !UIAccessibility.isVoiceOverRunning, !entranceElements.isEmpty else {
            endEntranceAnimation()
            return 0
        }

        // Finish layout so every element animates toward its final position.
        layoutIfNeeded()

        let reducesMotion = UIAccessibility.isReduceMotionEnabled
        let duration = reducesMotion ? min(entrance.duration, 0.4) : max(0, entrance.duration)
        let stagger = reducesMotion ? 0 : max(0, entrance.stagger)
        let span = duration + stagger * Double(entranceElements.count - 1)

        for (index, element) in entranceElements.enumerated() {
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
        pendingEntrance = nil

        // Stopped animators leave their views where they are, so restore them below.
        for animator in entranceAnimators where animator.state == .active {
            animator.stopAnimation(true)
        }
        entranceAnimators.removeAll()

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
        views += page.options.compactMap { optionRows[$0.id] }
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
