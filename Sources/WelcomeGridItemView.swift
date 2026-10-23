//
//  WelcomeGridItemView.swift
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

/// The built-in content of a grid card: an item's image above its title and subtitle.
/// It fills the card the grid draws behind it, supplying its own padding, and reads as one
/// VoiceOver element.
@MainActor
public final class WelcomeGridItemView: UIView {

    // MARK: - Content Views

    /// The image illustrating the item, drawn at the card's top leading corner.
    private let imageView = UIImageView()

    /// The item's name, shown prominently.
    private let titleLabel = UILabel()

    /// The explanation beneath the item's name.
    private let subtitleLabel = UILabel()

    // MARK: - Layout Constants

    /// The space between the card's edges and its content.
    private static let padding = UIEdgeInsets(top: 16, left: 14, bottom: 16, right: 14)

    /// The size reserved for the image, which scales to fit within it.
    private static let imageSize = CGSize(width: 26, height: 30)

    /// The space between the image and the title.
    private static let imageSpacing: CGFloat = 12

    /// The space between the title and the subtitle.
    private static let subtitleSpacing: CGFloat = 3

    // MARK: - Creation

    /// Creates the content for one item, using labels that scale with Dynamic Type.
    /// - Parameters:
    ///   - item: The image, title, and subtitle. An untinted image is drawn in the appearance's
    ///     body color.
    ///   - appearance: The flow's appearance, which supplies the text colors.
    public init(item: WelcomeMediaItem, appearance: WelcomeAppearance) {
        super.init(frame: .zero)

        // Tone the image down to the body color by default, so the item's name stands out.
        imageView.image = item.image
        imageView.isHidden = item.image == nil
        imageView.tintColor = item.tintColor ?? appearance.bodyColor
        imageView.contentMode = .scaleAspectFit

        // The labels wrap and follow the user's preferred text size.
        configure(titleLabel, text: item.title, style: .headline, color: appearance.titleColor)
        configure(subtitleLabel, text: item.subtitle, style: .caption1, color: appearance.bodyColor)
        [imageView, titleLabel, subtitleLabel].forEach(addSubview)

        // Read the item's name and description together instead of focusing each label.
        isAccessibilityElement = true
        accessibilityLabel = [item.title, item.subtitle].compactMap { $0 }.joined(separator: ", ")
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

    // MARK: - Sizing and Layout

    /// Includes the image, the wrapped text, and the padding.
    public override func sizeThatFits(_ size: CGSize) -> CGSize {
        CGSize(width: size.width, height: layoutContent(width: size.width, applying: false))
    }

    /// Stacks the image above the text, keeping the image at the reading direction's leading edge.
    public override func layoutSubviews() {
        super.layoutSubviews()
        layoutContent(width: bounds.width, applying: true)
    }

    /// Lays out the image, title, and subtitle from the top, or only measures them.
    /// - Parameters:
    ///   - width: The content's width.
    ///   - applying: Whether to move the views, rather than only measure them.
    /// - Returns: The content's height.
    @discardableResult
    private func layoutContent(width: CGFloat, applying: Bool) -> CGFloat {
        // Measure the labels inside the side padding.
        let padding = Self.padding
        let textWidth = max(0, width - padding.left - padding.right)
        let textSize = CGSize(width: textWidth, height: .greatestFiniteMagnitude)
        let container = CGRect(x: 0, y: 0, width: width, height: 0)
        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        var y = padding.top

        // Place the image at the top leading corner, with the text below it.
        if !imageView.isHidden {
            if applying {
                imageView.frame = CGRect(origin: CGPoint(x: padding.left, y: y), size: Self.imageSize)
                    .mirrored(in: container, when: isRightToLeft)
            }
            y += Self.imageSize.height + Self.imageSpacing
        }

        // Stack whichever labels have text, with a small gap between them.
        let labels = [titleLabel, subtitleLabel].filter { !$0.isHidden }
        for (index, label) in labels.enumerated() {
            if index > 0 {
                y += Self.subtitleSpacing
            }
            let height = ceil(label.sizeThatFits(textSize).height)
            if applying {
                label.frame = CGRect(x: padding.left, y: y, width: textWidth, height: height)
            }
            y += height
        }

        return y + padding.bottom
    }
}
