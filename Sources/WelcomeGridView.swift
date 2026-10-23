//
//  WelcomeGridView.swift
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

/// A grid of cards in equal-width columns, filled in reading order, whose entrance zooms and
/// fades each card in, spreading from the leading corner in a diagonal wave.
///
/// The grid draws each card's rounded background and animates the card as a whole; the cell's
/// content fills the card and fades in with it. Use `WelcomeMedia.grid(_:columns:)` for cards
/// made from `WelcomeMediaItem`s, or build the grid yourself with custom content:
///
/// ```swift
/// WelcomeMedia { appearance in
///     WelcomeGridView(cells: features.map { WelcomeCell(content: FeatureCard($0)) },
///                     appearance: appearance)
/// }
/// ```
@MainActor
public final class WelcomeGridView: UIView, WelcomeMediaView {

    // MARK: - Content

    /// The cards in reading order.
    private let cards: [WelcomeGridCardView]

    /// How many cards sit side by side in each row.
    private let columns: Int

    // MARK: - Layout Constants

    /// The space between neighboring cards, across and down.
    private static let spacing: CGFloat = 12

    /// The narrowest a card should be beside the text, so short titles stay on one line.
    private static let minimumCardWidth: CGFloat = 174

    // MARK: - Entrance Constants

    /// The scale each card zooms up from.
    private static let entranceScale: CGFloat = 0.85

    /// How long each card takes to fade in. Its zoom is a spring that settles shortly after.
    private static let fadeDuration: TimeInterval = 0.26

    /// How long each card's zoom takes to settle.
    private static let zoomDuration: TimeInterval = 0.52

    /// The delay between one diagonal of cards starting and the next.
    private static let stagger: TimeInterval = 0.06

    /// How long the cards take to fade in together with Reduce Motion on.
    private static let reducedFadeDuration: TimeInterval = 0.3

    // MARK: - Creation

    /// Creates a grid of cards styled from the flow's appearance.
    /// - Parameters:
    ///   - cells: The cards' contents and styles, in reading order.
    ///   - columns: How many cards sit side by side. Defaults to 2. Rows hold this many cards,
    ///     except the last, whose cards sit at the leading edge.
    ///   - appearance: The flow's appearance, which supplies the cards' default fill.
    public init(cells: [WelcomeCell], columns: Int = 2, appearance: WelcomeAppearance) {
        cards = cells.map { WelcomeGridCardView(cell: $0, appearance: appearance) }
        self.columns = max(1, columns)
        super.init(frame: .zero)

        // The grid assigns its cards' layout through their bounds and centers, so the entrance
        // can scale them without distorting their frames.
        cards.forEach(addSubview)
    }

    /// Creates a grid of the built-in cards, each showing an item's image above its title and
    /// subtitle.
    /// - Parameters:
    ///   - items: The cards to display, in reading order.
    ///   - columns: How many cards sit side by side. Defaults to 2.
    ///   - appearance: The flow's appearance, which supplies the cards' colors.
    public convenience init(items: [WelcomeMediaItem], columns: Int = 2, appearance: WelcomeAppearance) {
        self.init(cells: items.map { WelcomeCell(content: WelcomeGridItemView(item: $0, appearance: appearance)) },
                  columns: columns, appearance: appearance)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(cells:columns:appearance:)")
    }

    // MARK: - Sizing and Layout

    /// Keeps each card wide enough beside the text that short titles stay on one line.
    public var minimumWidthBesideText: CGFloat {
        CGFloat(columns) * Self.minimumCardWidth + CGFloat(columns - 1) * Self.spacing
    }

    /// Measures every row using the tallest card in it.
    public override func sizeThatFits(_ size: CGSize) -> CGSize {
        let heights = rowHeights(for: size.width)
        let height = heights.reduce(0, +) + CGFloat(max(0, heights.count - 1)) * Self.spacing
        return CGSize(width: size.width, height: height)
    }

    /// Keeps the columns equal and mirrors their reading order for right-to-left layouts.
    public override func layoutSubviews() {
        super.layoutSubviews()

        // The cards fill the width, so their outer edges line up with the page's text.
        let width = cardWidth(for: bounds.width)
        let heights = rowHeights(for: bounds.width)
        let isRightToLeft = effectiveUserInterfaceLayoutDirection == .rightToLeft
        var y: CGFloat = 0

        // Place each row of cards below the last. A short last row keeps its cards at the leading edge.
        for (row, height) in heights.enumerated() {
            for (column, card) in cardsInRow(row).enumerated() {
                let frame = CGRect(x: CGFloat(column) * (width + Self.spacing), y: y, width: width, height: height)
                card.setLayoutFrame(frame.mirrored(in: bounds, when: isRightToLeft))
            }
            y += height + Self.spacing
        }
    }

    /// The width of each card, after reserving the spacing between columns.
    private func cardWidth(for width: CGFloat) -> CGFloat {
        max(0, (width - CGFloat(columns - 1) * Self.spacing) / CGFloat(columns))
    }

    /// The cards in one row, in reading order.
    private func cardsInRow(_ row: Int) -> ArraySlice<WelcomeGridCardView> {
        let start = row * columns
        return cards[start..<min(start + columns, cards.count)]
    }

    /// Returns the natural height of each row, using the tallest card in it.
    private func rowHeights(for width: CGFloat) -> [CGFloat] {
        let cardSize = CGSize(width: cardWidth(for: width), height: .greatestFiniteMagnitude)
        let rows = (cards.count + columns - 1) / columns
        return (0..<rows).map { row in
            cardsInRow(row).map { $0.sizeThatFits(cardSize).height }.max() ?? 0
        }
    }

    // MARK: - Entrance

    /// Hides every card, slightly shrunk, ready to zoom in.
    public func prepareForEntrance() {
        for card in cards {
            card.alpha = 0
            card.transform = CGAffineTransform(scaleX: Self.entranceScale, y: Self.entranceScale)
        }
    }

    /// Zooms and fades each card in, a diagonal at a time from the leading corner, so each
    /// card starts alongside those the same number of steps away from it.
    /// Reduce Motion fades every card in together, at its full size.
    public func playEntrance(reducingMotion: Bool) {
        guard !reducingMotion else {
            cards.forEach { $0.transform = .identity }
            UIView.animate(withDuration: Self.reducedFadeDuration, delay: 0, options: [.allowUserInteraction]) {
                self.cards.forEach { $0.alpha = 1 }
            }
            return
        }

        for (index, card) in cards.enumerated() {
            // The row and column, in reading order, give how many diagonals the card is from the first.
            let delay = Double(index / columns + index % columns) * Self.stagger

            // The fade finishes early, while the spring leaves a little zoom after the card is legible.
            UIView.animate(withDuration: Self.fadeDuration, delay: delay, options: [.allowUserInteraction]) {
                card.alpha = 1
            }
            UIView.animate(withDuration: Self.zoomDuration, delay: delay, usingSpringWithDamping: 0.8,
                           initialSpringVelocity: 0, options: [.allowUserInteraction]) {
                card.transform = .identity
            }
        }
    }
}
