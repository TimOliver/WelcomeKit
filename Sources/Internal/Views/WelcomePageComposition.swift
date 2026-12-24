//
//  WelcomePageComposition.swift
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

/// The page's media, heading, descriptions and options, in their own coordinate space.
/// Both sheet fitting and on-screen layout use the same measurements. The surrounding
/// page decides how far to scroll and whether the content can rise between Back and Skip.
@MainActor
internal final class WelcomePageComposition: UIView {

    // MARK: - Page Configuration

    /// The page displayed by this view.
    private let page: WelcomePage

    /// The colors, fonts, and maximum width supplied by the host.
    private let appearance: WelcomeAppearance

    // MARK: - Content Views

    /// The page heading, with one label per line, also used as the destination for accessibility focus.
    let titleView = WelcomeTitleView()

    /// The optional main description below the heading.
    private let bodyLabel = UILabel()

    /// The optional secondary description below the body.
    private let captionLabel = UILabel()

    /// Persistent option controls in the page's display order.
    private var optionRows: [WelcomeOptionRow] = []

    /// The custom media view created for this page, if one was supplied.
    let mediaView: (any WelcomeMediaView)?

    /// Blur the composited artwork, including its mask. The outer view stays unclipped
    /// so the entrance can soften the silhouette and media can draw its own shadows.
    private let mediaContainer: UIView?

    // MARK: - Layout Constants

    /// The text column's share of the width when the columns sit side by side.
    private static let textColumnShare: CGFloat = 0.55

    /// Media can borrow width only when the text's usual share exceeds this width.
    private static let minimumTextColumnWidth: CGFloat = 240

    /// The widest the two columns grow together, so they don't drift apart on large screens.
    static let maximumSideBySideWidth: CGFloat = 980

    // MARK: - Initialization

    /// Builds the page's views once. The host's media and each switch keep their state across visits.
    init(page: WelcomePage, appearance: WelcomeAppearance,
         onSelectionChanged: @escaping (WelcomeOption.ID, Bool) -> Void) {
        self.page = page
        self.appearance = appearance
        mediaView = page.media?.makeView(appearance: appearance)
        mediaContainer = mediaView.map { _ in UIView() }
        super.init(frame: .zero)

        // We assign resting frames explicitly so resizing never disturbs entrance transforms.
        autoresizesSubviews = false
        if let mediaContainer, let mediaView {
            mediaContainer.autoresizesSubviews = false
            mediaContainer.addSubview(mediaView)
            addSubview(mediaContainer)
        }
        addSubview(titleView)
        addSubview(bodyLabel)
        addSubview(captionLabel)
        configureText()

        // Each option reports its own identifier, even when the page is off screen.
        for option in page.options {
            let row = WelcomeOptionRow(option: option, appearance: appearance) { selected in
                onSelectionChanged(option.id, selected)
            }
            row.accessibilityIdentifier = "welcome.option.\(page.id.rawValue).\(option.id.rawValue)"
            optionRows.append(row)
            addSubview(row)
        }
    }

    /// A composition requires the host's page definition and selection handler.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(page:appearance:onSelectionChanged:)")
    }

    // MARK: - Measurement and Layout

    /// Resting geometry in reading order, shared by sheet measurement and on-screen layout.
    private struct Layout {
        let size: CGSize
        let text: TextColumn
        let textOrigin: CGPoint
        let mediaFrame: CGRect
    }

    /// A sheet measures with an unlimited height and no direction. Only the display pass
    /// places views, using the page's reading direction even if the media overrides its own.
    func layout(in space: CGSize, sideBySide: Bool, columnTextHeight: CGFloat = .greatestFiniteMagnitude,
                applyingFor direction: UIUserInterfaceLayoutDirection?) -> CGSize {
        let layout: Layout
        if sideBySide, let mediaView {
            layout = columnLayout(in: space, textHeight: columnTextHeight, mediaView: mediaView)
        } else {
            layout = stackedLayout(in: space)
        }
        guard let direction else { return layout.size }

        // Mirror once, after both columns and the gaps between them have been measured.
        let container = CGRect(origin: .zero, size: layout.size)
        let rtl = direction == .rightToLeft
        if let mediaContainer {
            mediaContainer.setLayoutFrame(layout.mediaFrame.mirrored(in: container, when: rtl))
            mediaView?.setLayoutFrame(mediaContainer.bounds)
        }
        for (view, frame) in layout.text.frames {
            let placed = frame.offsetBy(dx: layout.textOrigin.x, dy: layout.textOrigin.y)
            view.setLayoutFrame(placed.mirrored(in: container, when: rtl))
        }
        return layout.size
    }

    /// Let the gap grow only into spare space so it never makes an otherwise fitting page scroll.
    private func stackedLayout(in space: CGSize) -> Layout {
        let width = min(space.width, max(1, appearance.maximumContentWidth))
        let media = mediaSize(.aboveText, fitting: CGSize(width: width, height: .greatestFiniteMagnitude))
        let text = measureText(width: width)
        let remaining = space.height - media.height - text.height
        let spacing = page.stackedLayout.mediaSpacing
        let gap = mediaView == nil ? 0 : max(0, min(spacing.upperBound, max(spacing.lowerBound, remaining)))
        let origin = CGPoint(x: 0, y: media.height + gap)
        return Layout(size: CGSize(width: width, height: origin.y + text.height), text: text,
                      textOrigin: origin, mediaFrame: CGRect(origin: .zero, size: media))
    }

    /// Centre the pair as a unit. Keep both wrapping widths fixed when the visible
    /// edges leave more space between the columns than the requested gap.
    private func columnLayout(in space: CGSize, textHeight: CGFloat, mediaView: any WelcomeMediaView) -> Layout {
        let width = min(space.width, Self.maximumSideBySideWidth)
        let gap = min(width, max(0, page.columnLayout.spacing))
        let columns = sideBySideColumns(forWidth: width - gap, mediaView: mediaView)
        let media = mediaSize(.besideText, fitting: CGSize(width: columns.media, height: space.height))
        var text = measureText(width: columns.text)
        if !optionRows.isEmpty && text.height > textHeight {
            text.tightenSpacing()
        }
        let height = max(text.height, media.height)
        let x = (columns.media - media.width) / 2
        let inset = mediaView.allowsColumnBalancing ? balancingInset(for: text, width: columns.text, gap: gap) : 0
        let textOrigin = CGPoint(x: x + inset, y: (height - text.height) / 2)
        let mediaFrame = CGRect(x: x + columns.text + gap - inset, y: (height - media.height) / 2,
                                width: media.width, height: media.height)
        return Layout(size: CGSize(width: width, height: height), text: text,
                      textOrigin: textOrigin, mediaFrame: mediaFrame)
    }

    /// A switch fills the text column, so it leaves no trailing space to redistribute.
    /// Ignore the first 24 points of raggedness and never let the column frames overlap.
    private func balancingInset(for text: TextColumn, width: CGFloat, gap: CGFloat) -> CGFloat {
        guard text.hasWrappedBody, optionRows.isEmpty else { return 0 }
        let excess = max(0, width - text.usedWidth - 24)
        return min(8, floor(min(gap, excess) / 2))
    }

    /// Divides the remaining width between text and media after reserving the gap.
    private func sideBySideColumns(forWidth columnsWidth: CGFloat, mediaView: any WelcomeMediaView) -> (text: CGFloat, media: CGFloat) {
        // Media that compresses poorly can claim more than its usual share, but the text keeps a
        // readable width.
        let mediaMinimum = min(mediaView.minimumWidthBesideText, columnsWidth - Self.minimumTextColumnWidth)
        let textWidth = max(0, min(floor(columnsWidth * Self.textColumnShare), columnsWidth - mediaMinimum))
        return (textWidth, columnsWidth - textWidth)
    }

    /// Frames relative to the text column, before the media size determines its final origin.
    private struct TextColumn {
        var frames: [(view: UIView, frame: CGRect)] = []
        var height: CGFloat = 0
        var usedWidth: CGFloat = 0
        var hasWrappedBody = false

        /// Keep the measured line breaks and touch targets. On short screens use
        /// smaller gaps between paragraphs, with a little more above the switches.
        mutating func tightenSpacing() {
            height = 0
            for index in frames.indices {
                if index > 0 {
                    height += frames[index].view is WelcomeOptionRow ? 12 : 8
                }
                frames[index].frame.origin.y = height
                height = frames[index].frame.maxY
            }
        }
    }

    /// Measures each visible label and row once, retaining its position for this pass only.
    private func measureText(width: CGFloat) -> TextColumn {
        var column = TextColumn()

        // The description sits closer to the title than the caption does to the description.
        // A missing description leaves no space of its own.
        let labels: [UIView] = [titleView, bodyLabel, captionLabel].filter { !$0.isHidden }
        for (index, label) in labels.enumerated() {
            if index > 0 {
                column.height += labels[index - 1] === titleView ? 12 : 16
            }
            var labelWidth = width
            if label === bodyLabel, let maximum = page.maximumBodyWidth {
                labelWidth = min(width, max(0, maximum))
            }
            let size = label.sizeThatFits(CGSize(width: labelWidth, height: .greatestFiniteMagnitude))
            column.usedWidth = max(column.usedWidth, size.width)
            // An attributed run can be taller than the base font on a single line.
            if label === bodyLabel, case .plain? = page.body {
                column.hasWrappedBody = size.height > ceil(bodyLabel.font.lineHeight)
            }
            let frame = CGRect(x: 0, y: column.height, width: labelWidth, height: labelWidth > 0 ? ceil(size.height) : 0)
            column.frames.append((label, frame))
            column.height = frame.maxY
        }

        // The first option gets a larger gap to separate the switches from the description.
        for (index, row) in optionRows.enumerated() {
            column.height += index == 0 ? 24 : 12
            let size = row.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            let frame = CGRect(x: 0, y: column.height, width: width, height: size.height)
            column.frames.append((row, frame))
            column.height = frame.maxY
        }
        return column
    }

    /// Asks the media for its size in the space it's offered: the column's width, and beside the
    /// text, the height available without scrolling. The result's width is capped at the column,
    /// and invalid values are replaced. Measuring leaves the media's frame alone, so the
    /// controller can measure pages for the sheet at any time. Media may be narrower than its
    /// column; the page then aligns it with the text.
    private func mediaSize(_ placement: WelcomeMediaPlacement, fitting space: CGSize) -> CGSize {
        guard let mediaView, space.width > 0 else { return .zero }
        let preferred = mediaView.preferredSize(fitting: space, placement: placement)

        // A bad host sizing result must not introduce an invalid view frame.
        let width = preferred.width.isFinite && preferred.width > 0 ? min(preferred.width, space.width) : space.width

        // Rounding must still respect fractional margins and the width offered to the media.
        return CGSize(width: min(space.width, ceil(width)),
                      height: ceil(preferred.height.isFinite ? max(0, preferred.height) : 240))
    }

    /// Whether any of the page's elements, with the composition at an origin, would overlap Back
    /// or Skip at the page's resting scroll position.
    func elements(at origin: CGPoint, intersect obstacles: [CGRect]) -> Bool {
        guard !obstacles.isEmpty else { return false }

        // Gather every visible element that could sit beneath a button.
        var elements: [UIView] = [titleView, bodyLabel, captionLabel].filter { !$0.isHidden }
        if let mediaContainer, let mediaView {
            // Custom media may contain empty margins. Give it the current layout before asking
            // which part is occupied, so those margins don't unnecessarily reserve the whole row.
            mediaView.layoutIfNeeded()
            elements.append(mediaContainer)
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
                if let mediaView, element === mediaContainer {
                    return mediaView.contentIntersects(localRect)
                }
                return element.bounds.intersects(localRect)
            }
        }
    }

    // MARK: - Text and Dynamic Type

    /// Applies the configured text using fonts scaled from the original appearance values.
    func configureText() {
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

    /// Configures a plain or attributed description while preserving the host's text attributes,
    /// hiding the label when the text is `nil`. The font applies to plain text and to attributed
    /// ranges without one, and the color is the label's fallback.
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

        // Plain text becomes attribute-free attributed text, which takes the label's font and color.
        label.attributedText = text.map { scaledText($0, font: font, style: style) }
    }

    /// Converts page text to attributed text with every font scaled for Dynamic Type. Plain text
    /// stays free of attributes so the label's font and color apply, while attributed text has
    /// each font scaled from its original size, using the base font for ranges without one.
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
    func entranceElementViews() -> [UIView] {
        var views: [UIView] = []
        if let mediaContainer {
            views.append(mediaContainer)
        }
        views += titleView.lineLabels
        views += [bodyLabel, captionLabel].filter { !$0.isHidden }
        views += optionRows
        return views
    }
}
