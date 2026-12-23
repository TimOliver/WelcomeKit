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

    /// The least space between the media and text when they sit in one column. Short screens,
    /// like iPhone Duo's outer display, need it this snug for the page to fit without scrolling.
    static let minimumMediaTextGap: CGFloat = 24

    /// The most space between the media and text when they sit in one column. Pages with spare
    /// height, like those in a sheet on iPad, grow the gap toward this so the media can breathe.
    static let maximumMediaTextGap: CGFloat = 32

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

    /// Fits the composition inside the page margins. A sheet offers unbounded height and
    /// passes nil to measure without moving any views. For display the page supplies
    /// its own reading direction because a semantic override need not reach subviews.
    func layout(in space: CGSize, sideBySide: Bool, applyingFor direction: UIUserInterfaceLayoutDirection?) -> CGSize {
        let width = sideBySide ? min(space.width, Self.maximumSideBySideWidth)
                               : min(space.width, max(1, appearance.maximumContentWidth))
        let text: TextColumn
        let textOrigin: CGPoint
        let mediaFrame: CGRect
        let height: CGFloat

        if sideBySide, let mediaView {
            // Center the pair as a unit. A narrow illustration leaves spare space at the
            // outer edges of the pair, keeping the gap between the two columns constant.
            let gap = min(width, max(0, page.columnLayout.spacing))
            let columns = sideBySideColumns(forWidth: width - gap, mediaView: mediaView)
            let media = mediaSize(.besideText, fitting: CGSize(width: columns.media, height: space.height))
            text = measureText(width: columns.text)
            height = max(text.height, media.height)
            let x = (columns.media - media.width) / 2
            textOrigin = CGPoint(x: x, y: (height - text.height) / 2)
            mediaFrame = CGRect(x: x + columns.text + gap, y: (height - media.height) / 2,
                                width: media.width, height: media.height)
        } else {
            // Stacked media keeps its natural height. Only spend spare space on the gap,
            // so a roomier gap can never cause scrolling or consume the page's padding.
            let media = mediaSize(.aboveText, fitting: CGSize(width: width, height: .greatestFiniteMagnitude))
            text = measureText(width: width)
            let remaining = space.height - media.height - text.height
            let gap = mediaView == nil ? 0 : min(Self.maximumMediaTextGap, max(Self.minimumMediaTextGap, remaining))
            mediaFrame = CGRect(origin: .zero, size: media)
            textOrigin = CGPoint(x: 0, y: media.height + gap)
            height = textOrigin.y + text.height
        }

        let size = CGSize(width: width, height: height)
        guard let direction else { return size }

        // Mirror once in composition coordinates. This aligns a short description and
        // narrow media with the leading edge of the heading in either reading direction.
        let container = CGRect(origin: .zero, size: size)
        let rtl = direction == .rightToLeft
        if let mediaContainer {
            mediaContainer.setLayoutFrame(mediaFrame.mirrored(in: container, when: rtl))
            mediaView?.setLayoutFrame(mediaContainer.bounds)
        }
        for (view, frame) in text.frames {
            let placed = frame.offsetBy(dx: textOrigin.x, dy: textOrigin.y)
            view.setLayoutFrame(placed.mirrored(in: container, when: rtl))
        }
        return size
    }

    /// Divides the remaining width between text and media after reserving the gap.
    private func sideBySideColumns(forWidth columnsWidth: CGFloat, mediaView: any WelcomeMediaView) -> (text: CGFloat, media: CGFloat) {
        // Media that compresses poorly can claim more than its usual share, but the text keeps a
        // readable width.
        let list = mediaView as? WelcomeListView
        let preferred = list?.preferredWidthBesideText ?? mediaView.minimumWidthBesideText
        let mediaMinimum = min(preferred, columnsWidth - Self.minimumTextColumnWidth)
        let textWidth = max(0, min(floor(columnsWidth * Self.textColumnShare), columnsWidth - mediaMinimum))
        let mediaWidth = columnsWidth - textWidth

        // A final word on its own can leave a wide visual gap. Try a single wider measure
        // of the paragraph, keeping the margins, heading origin and column gap fixed.
        guard let list, !bodyLabel.isHidden, optionRows.isEmpty else { return (textWidth, mediaWidth) }
        let spare = min(preferred, mediaWidth) - list.minimumWidthBesideText
        let limit = page.maximumBodyWidth ?? .greatestFiniteMagnitude
        guard spare > 0, limit > textWidth else { return (textWidth, mediaWidth) }
        let extra = min(spare, limit - textWidth)
        func bodyHeight(at width: CGFloat) -> CGFloat {
            ceil(bodyLabel.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
        }
        if bodyHeight(at: textWidth + extra) < bodyHeight(at: textWidth),
           list.rowsFit(at: mediaWidth - extra, comparedTo: mediaWidth) {
            return (textWidth + extra, mediaWidth - extra)
        }
        return (textWidth, mediaWidth)
    }

    /// Frames relative to the text column, before the media size determines its final origin.
    private struct TextColumn {
        var frames: [(UIView, CGRect)] = []
        var height: CGFloat = 0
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

        // Round up to whole points, using a fallback height when the media returns an invalid one.
        return CGSize(width: ceil(width), height: ceil(preferred.height.isFinite ? max(0, preferred.height) : 240))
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
