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

    /// The item's wrapping headline and optional subtitle.
    private let labels: WelcomeLabelPair

    // MARK: - Layout Constants

    /// The space between the card's edges and its content.
    private static let padding = UIEdgeInsets(top: 16, left: 14, bottom: 16, right: 14)

    /// The size reserved for the image, which scales to fit within it.
    private static let imageSize = CGSize(width: 26, height: 30)

    /// The space between the image and the title.
    private static let imageSpacing: CGFloat = 12

    // MARK: - Creation

    /// Creates the content for one item, using labels that scale with Dynamic Type.
    /// - Parameters:
    ///   - item: The image, title, and subtitle. An untinted image is drawn in the appearance's
    ///     body color.
    ///   - appearance: The flow's appearance, which supplies the text colors.
    public init(item: WelcomeMediaItem, appearance: WelcomeAppearance) {
        labels = WelcomeLabelPair(item: item, appearance: appearance, subtitleStyle: .caption1)
        super.init(frame: .zero)

        // Tone the image down to the body color by default, so the item's name stands out.
        imageView.image = item.image
        imageView.isHidden = item.image == nil
        imageView.tintColor = item.tintColor ?? appearance.bodyColor
        imageView.contentMode = .scaleAspectFit

        [imageView, labels.title, labels.detail].forEach(addSubview)

        // Read the item's name and description together instead of focusing each label.
        isAccessibilityElement = true
        accessibilityLabel = [item.title, item.subtitle].compactMap { $0 }.joined(separator: ", ")
    }

    /// Grid items need the media item and the flow's appearance.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(item:appearance:)")
    }

    // MARK: - Sizing and Layout

    /// Includes the image, the wrapped text, and the padding.
    public override func sizeThatFits(_ size: CGSize) -> CGSize {
        let padding = Self.padding
        let width = max(0, size.width - padding.left - padding.right)
        return CGSize(width: size.width, height: textTop + labels.height(forWidth: width) + padding.bottom)
    }

    /// The optional image reserves its height and a gap above the text.
    private var textTop: CGFloat {
        Self.padding.top + (imageView.isHidden ? 0 : Self.imageSize.height + Self.imageSpacing)
    }

    /// Stacks the image above the labels at the card's leading edge.
    public override func layoutSubviews() {
        super.layoutSubviews()

        let padding = Self.padding
        if !imageView.isHidden {
            let origin = CGPoint(x: padding.left, y: padding.top)
            imageView.frame = CGRect(origin: origin, size: Self.imageSize)
                .mirrored(in: bounds, when: effectiveUserInterfaceLayoutDirection == .rightToLeft)
        }

        // Equal side padding keeps the text column in the same place in either direction.
        let column = CGRect(x: padding.left, y: textTop, width: max(0, bounds.width - padding.left - padding.right),
                            height: max(0, bounds.height - textTop - padding.bottom))
        labels.layout(in: column, centered: false)
    }
}
