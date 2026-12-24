//
//  WelcomeListItemView.swift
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

/// The built-in content of a list row: an item's image on a tinted tile beside its title and
/// subtitle. It fills the row the list draws behind it, supplying its own padding, and reads as
/// one VoiceOver element.
@MainActor
public final class WelcomeListItemView: UIView {

    // MARK: - Content Views

    /// The tinted tile behind the item's image.
    private let tileView = UIImageView()

    /// The item's wrapping headline and optional subtitle.
    private let labels: WelcomeLabelPair

    /// The tile's color, or `nil` to follow the view's tint color.
    private let tileColor: UIColor?

    // MARK: - Layout Constants

    /// The space between the row's edges and its content.
    private static let padding: CGFloat = 14

    /// The width and height of the image's tile.
    private static let tileSize: CGFloat = 44

    /// The space between the tile and the text.
    private static let tileSpacing: CGFloat = 14

    // MARK: - Creation

    /// Creates the content for one item, using labels that scale with Dynamic Type.
    /// - Parameters:
    ///   - item: The image, title, and subtitle. The tile behind the image is filled with the
    ///     item's tint color, or the flow's tint color by default.
    ///   - appearance: The flow's appearance, which supplies the text colors.
    public init(item: WelcomeMediaItem, appearance: WelcomeAppearance) {
        tileColor = item.tintColor
        labels = WelcomeLabelPair(item: item, appearance: appearance, subtitleStyle: .subheadline)
        super.init(frame: .zero)

        configureTile(image: item.image)

        [tileView, labels.title, labels.detail].forEach(addSubview)

        // Combine the item and its explanation into a single VoiceOver stop.
        isAccessibilityElement = true
        accessibilityLabel = [item.title, item.subtitle].compactMap { $0 }.joined(separator: ". ")
    }

    /// List rows need the media item and the flow's appearance.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(item:appearance:)")
    }

    // MARK: - Image Tile

    /// Use a consistent symbol size and keep small artwork at its natural size.
    /// Scale larger images down to fit the rounded tile.
    private func configureTile(image: UIImage?) {
        tileView.isHidden = image == nil
        guard let image else { return }
        tileView.image = image
        tileView.tintColor = .white
        tileView.layer.cornerRadius = 12
        tileView.clipsToBounds = true
        tileView.contentMode = .center
        if image.isSymbolImage {
            tileView.preferredSymbolConfiguration = UIImage.SymbolConfiguration(pointSize: 20, weight: .semibold)
        } else if max(image.size.width, image.size.height) > Self.tileSize {
            tileView.contentMode = .scaleAspectFit
        }
        updateTileColor()
    }

    /// Keeps an untinted item's tile in step with the flow's tint color.
    public override func tintColorDidChange() {
        super.tintColorDidChange()
        updateTileColor()
    }

    /// Fills the tile with the item's color, or the view's tint color without one.
    private func updateTileColor() {
        tileView.backgroundColor = tileColor ?? tintColor
    }

    // MARK: - Sizing and Layout

    /// Fits the wrapped labels beside the fixed-size tile.
    public override func sizeThatFits(_ size: CGSize) -> CGSize {
        let textHeight = labels.height(forWidth: textWidth(for: size.width))
        let contentHeight = max(tileView.isHidden ? 0 : Self.tileSize, textHeight)
        return CGSize(width: size.width, height: contentHeight + Self.padding * 2)
    }

    /// Centers the tile and text vertically, with the tile at the reading direction's leading edge.
    public override func layoutSubviews() {
        super.layoutSubviews()

        // Lay out left to right, then mirror each frame for right-to-left.
        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft

        // Center the tile in the row, with the text beside it, or at the padding without an image.
        tileView.frame = CGRect(x: Self.padding, y: (bounds.height - Self.tileSize) / 2,
                                width: Self.tileSize, height: Self.tileSize)
            .mirrored(in: bounds, when: isRightToLeft)

        // Mirror the whole text column so the title and subtitle always share an edge.
        let column = CGRect(x: textLeading, y: 0, width: textWidth(for: bounds.width), height: bounds.height)
        labels.layout(in: column.mirrored(in: bounds, when: isRightToLeft))
    }

    /// Without a tile, only the row's outer padding precedes the text.
    private var textLeading: CGFloat {
        Self.padding + (tileView.isHidden ? 0 : Self.tileSize + Self.tileSpacing)
    }

    /// The width left for the text beside the tile.
    private func textWidth(for width: CGFloat) -> CGFloat {
        max(0, width - textLeading - Self.padding)
    }
}
