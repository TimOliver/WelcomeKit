//
//  WelcomeListRowView.swift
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

/// One rounded row in a list, with an image on a tinted tile beside its title and subtitle.
/// Its background is a separate view, so the entrance can grow it from the leading edge
/// by animating its width, without masking the row.
@MainActor
internal final class WelcomeListRowView: UIView {

    // MARK: - Content Views

    /// The rounded background behind the row's content.
    let backgroundView = UIView()

    /// The tinted tile behind the item's image.
    private let tileView = UIImageView()

    /// The item's name, shown prominently.
    private let titleLabel = UILabel()

    /// The explanation beneath the item's name.
    private let subtitleLabel = UILabel()

    /// The tile and labels the entrance fades in over the growing background.
    var contentViews: [UIView] {
        [tileView, titleLabel, subtitleLabel]
    }

    /// The tile's color, or `nil` to follow the view's tint color.
    private let tileColor: UIColor?

    // MARK: - Entrance State

    /// Whether the background is collapsed to a square at the leading edge, ready for the
    /// entrance to grow it across the row. Animate a change by laying out in an animation block.
    var isCollapsed = false {
        didSet {
            guard isCollapsed != oldValue else { return }
            setNeedsLayout()
        }
    }

    // MARK: - Layout Constants

    /// The space between the row's edges and its content.
    private static let padding: CGFloat = 14

    /// The width and height of the image's tile.
    private static let tileSize: CGFloat = 44

    /// The space between the tile and the text.
    private static let tileSpacing: CGFloat = 14

    /// The space between the title and the subtitle.
    private static let subtitleSpacing: CGFloat = 3

    // MARK: - Creation

    /// Creates a row for one item, using labels that scale with Dynamic Type.
    /// - Parameters:
    ///   - item: The row's image, title, and subtitle.
    ///   - appearance: The flow's appearance, which supplies the row's colors.
    init(item: WelcomeMediaItem, appearance: WelcomeAppearance) {
        tileColor = item.tintColor
        super.init(frame: .zero)

        // Style the background as a rounded card on the page's secondary background.
        backgroundView.backgroundColor = appearance.secondaryBackgroundColor
        backgroundView.layer.cornerRadius = 17
        addSubview(backgroundView)

        // Draw the image in white, centered on its tile at a consistent symbol size.
        tileView.image = item.image
        tileView.isHidden = item.image == nil
        tileView.tintColor = .white
        tileView.contentMode = .center
        tileView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)
        tileView.layer.cornerRadius = 12
        updateTileColor()

        // The labels wrap and follow the user's preferred text size.
        configure(titleLabel, text: item.title, style: .headline, color: appearance.titleColor)
        configure(subtitleLabel, text: item.subtitle, style: .subheadline, color: appearance.bodyColor)
        contentViews.forEach(addSubview)

        // Combine the item and its explanation into a single VoiceOver stop.
        isAccessibilityElement = true
        accessibilityLabel = [item.title, item.subtitle].compactMap { $0 }.joined(separator: ". ")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(item:appearance:)")
    }

    /// Applies a multiline Dynamic Type style to a label, hiding it when there's no text.
    private func configure(_ label: UILabel, text: String?, style: UIFont.TextStyle, color: UIColor) {
        label.text = text
        label.isHidden = text == nil
        label.font = .preferredFont(forTextStyle: style)
        label.adjustsFontForContentSizeCategory = true
        label.textColor = color
        label.numberOfLines = 0
    }

    // MARK: - Tint

    /// Keeps an untinted item's tile in step with the flow's tint color.
    override func tintColorDidChange() {
        super.tintColorDidChange()
        updateTileColor()
    }

    /// Fills the tile with the item's color, or the view's tint color without one.
    private func updateTileColor() {
        tileView.backgroundColor = tileColor ?? tintColor
    }

    // MARK: - Sizing and Layout

    /// Fits the wrapped labels beside the fixed-size tile.
    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let textHeight = measureText(width: textWidth(for: size.width)).total
        let contentHeight = max(tileView.isHidden ? 0 : Self.tileSize, textHeight)
        return CGSize(width: size.width, height: contentHeight + Self.padding * 2)
    }

    /// Centers the tile and text vertically, with the tile at the reading direction's leading edge.
    override func layoutSubviews() {
        super.layoutSubviews()

        // Lay out left to right, then mirror each frame for right-to-left.
        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft

        // The collapsed background is a square at the leading edge, enclosing the tile.
        let backgroundWidth = isCollapsed ? min(bounds.width, bounds.height) : bounds.width
        backgroundView.frame = CGRect(x: 0, y: 0, width: backgroundWidth, height: bounds.height)
            .mirrored(in: bounds, when: isRightToLeft)

        // Center the tile in the row, with the text beside it, or at the padding without an image.
        tileView.frame = CGRect(x: Self.padding, y: (bounds.height - Self.tileSize) / 2,
                                width: Self.tileSize, height: Self.tileSize)
            .mirrored(in: bounds, when: isRightToLeft)
        let textX = tileView.isHidden ? Self.padding : Self.padding + Self.tileSize + Self.tileSpacing

        // Center the text vertically, with the subtitle just below the title.
        let width = textWidth(for: bounds.width)
        let text = measureText(width: width)
        let titleFrame = CGRect(x: textX, y: (bounds.height - text.total) / 2, width: width, height: text.title)
        titleLabel.frame = titleFrame.mirrored(in: bounds, when: isRightToLeft)
        subtitleLabel.frame = CGRect(x: textX, y: titleFrame.maxY + Self.subtitleSpacing, width: width, height: text.subtitle)
            .mirrored(in: bounds, when: isRightToLeft)
    }

    /// The width left for the text beside the tile.
    private func textWidth(for width: CGFloat) -> CGFloat {
        let leading = tileView.isHidden ? Self.padding : Self.padding + Self.tileSize + Self.tileSpacing
        return max(0, width - leading - Self.padding)
    }

    /// Measures the labels at a width, leaving out the subtitle and its spacing when it's hidden.
    private func measureText(width: CGFloat) -> (title: CGFloat, subtitle: CGFloat, total: CGFloat) {
        let size = CGSize(width: width, height: .greatestFiniteMagnitude)
        let title = ceil(titleLabel.sizeThatFits(size).height)
        guard !subtitleLabel.isHidden else { return (title, 0, title) }
        let subtitle = ceil(subtitleLabel.sizeThatFits(size).height)
        return (title, subtitle, title + Self.subtitleSpacing + subtitle)
    }
}
