//
//  SampleCardsView.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit
import WelcomeKit

/// Arranges three original project cards in a fan for the optional samples page.
@MainActor
final class SampleCardsView: UIView, WelcomeMediaView {

    // MARK: - Private Properties

    /// The blue card positioned behind the left edge of the front card.
    private let left = SampleCardView(title: "ORBIT", subtitle: "Plan a launch",
                                      colors: [.systemCyan, .systemBlue], symbol: "moon.stars.fill")

    /// The green card positioned behind the right edge of the front card.
    private let right = SampleCardView(title: "WILDS", subtitle: "Find inspiration",
                                       colors: [.systemMint, .systemGreen], symbol: "leaf.fill")

    /// The orange card centered above the other two cards.
    private let frontCard = SampleCardView(title: "SPARK", subtitle: "Start something new",
                                            colors: [.systemOrange, .systemRed], symbol: "sparkles")

    // MARK: - Layout Constants

    /// The share of the media height the cards use, leaving room for the rear cards' tilt.
    private static let cardHeightShare: CGFloat = 0.9

    /// Each card's width as a share of its height: tall and narrow, so they read as cards.
    private static let cardAspectRatio: CGFloat = 0.56

    /// The fan's width as a multiple of a card's height, covering the rear cards' offset and tilt.
    private static let fanWidthRatio: CGFloat = 1.45

    // MARK: - Entrance State

    /// The rear cards waiting to fan out, which sit upright behind the front card until then.
    private var tuckedCards: [SampleCardView] = []

    // MARK: - View Creation

    /// Installs the cards in display order and describes them as one illustration.
    override init(frame: CGRect) {
        super.init(frame: frame)

        // Add the front card last, so it overlaps the two rear cards.
        [left, right, frontCard].forEach(addSubview)

        // Describe the fan to VoiceOver as a single image.
        isAccessibilityElement = true
        accessibilityTraits = .image
        accessibilityLabel = "Three starter project cards: Orbit, Wilds, and Spark"
    }

    /// The sample builds and arranges its cards in code.
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Sizing & Layout

    /// Where one card rests in the fan: its center, and the tilt applied around it.
    private struct Placement {
        var center: CGPoint
        var transform: CGAffineTransform
    }

    /// The size of every card, preserving the card aspect ratio as the available media size
    /// changes. The cards are tall and narrow, so they read as cards rather than tiles on wide layouts.
    private var cardSize: CGSize {
        let height = min(bounds.height * Self.cardHeightShare, bounds.width / Self.fanWidthRatio)
        return CGSize(width: height * Self.cardAspectRatio, height: height)
    }

    /// Where each card rests once the fan has spread, whether or not its entrance has played.
    /// The overlap checks use these, so the page's layout doesn't depend on the entrance.
    private func restingPlacement(of card: SampleCardView) -> Placement {
        let size = cardSize

        // Spread the rear cards to either side and slightly lower, with the front card raised
        // between them. Tilt the rear cards outward by 12 degrees.
        switch card {
        case left:
            return Placement(center: CGPoint(x: bounds.midX - size.width * 0.62, y: bounds.midY + size.height * 0.06),
                             transform: CGAffineTransform(rotationAngle: -.pi / 15))
        case right:
            return Placement(center: CGPoint(x: bounds.midX + size.width * 0.62, y: bounds.midY + size.height * 0.06),
                             transform: CGAffineTransform(rotationAngle: .pi / 15))
        default:
            return Placement(center: CGPoint(x: bounds.midX, y: bounds.midY - size.height * 0.06),
                             transform: .identity)
        }
    }

    /// Fits the three cards within the media region and angles the rear cards outward.
    /// Rear cards still waiting for the entrance sit upright, squared up behind the front card.
    override func layoutSubviews() {
        super.layoutSubviews()

        // Size through bounds rather than frame, so the rear cards' rotation doesn't distort them.
        let size = cardSize
        let front = restingPlacement(of: frontCard)
        for card in [left, right, frontCard] {
            card.bounds = CGRect(origin: .zero, size: size)
            let placement = tuckedCards.contains(card) ? front : restingPlacement(of: card)
            card.center = placement.center
            card.transform = placement.transform
        }
    }

    /// Reserves a region proportional to the page width, capped on wide layouts.
    /// Beside the text, the fan fits the column's height as well as its width.
    func preferredSize(fitting size: CGSize, placement: WelcomeMediaPlacement) -> CGSize {
        // Leave room for the switch below a two-line heading in split screen.
        let height = min(size.width * 0.72, placement == .aboveText ? 232 : 240, size.height)
        guard placement == .besideText else {
            return CGSize(width: size.width, height: height)
        }

        // Beside the text, take only the fan's own width, so it sits centered in its column.
        let fanWidth = ceil(height * Self.cardHeightShare * Self.fanWidthRatio)
        return CGSize(width: min(fanWidth, size.width), height: height)
    }

    /// The fan and its shadows occupy the center of the view. Its empty sides can sit beside
    /// Back when a tall page needs the space at the top of the safe area. The overlap check
    /// below is finer still, following each tilted card.
    var contentBounds: CGRect {
        // Find each card's resting frame, as its tilted outline's bounding rectangle.
        let size = cardSize
        let cards = [left, right, frontCard].map { card in
            let placement = restingPlacement(of: card)
            return CGRect(x: -size.width / 2, y: -size.height / 2, width: size.width, height: size.height)
                .applying(placement.transform)
                .offsetBy(dx: placement.center.x, dy: placement.center.y)
        }.reduce(CGRect.null) { $0.union($1) }
        let shadows = cards.offsetBy(dx: 0, dy: 10).insetBy(dx: -14, dy: -14)
        return cards.union(shadows)
    }

    /// Checks each tilted card separately, so Back can occupy the fan's empty upper corners.
    /// Include the shadows in the check to leave a little breathing room around the artwork.
    func contentIntersects(_ rect: CGRect) -> Bool {
        [left, right, frontCard].contains { card in
            let placement = restingPlacement(of: card)
            return card.contentIntersects(rect, center: placement.center, transform: placement.transform)
        }
    }

    // MARK: - Entrance

    /// Hides the cards, with the rear cards tucked upright behind the front card, ready to fan out.
    func prepareForEntrance() {
        [left, right, frontCard].forEach { $0.alpha = 0 }
        tuckedCards = [left, right]
        setNeedsLayout()
    }

    /// Fades the front card in, then fans each rear card out from behind it in turn, fading
    /// it in as it tilts and slides to its resting place. The front card stays upright throughout.
    /// Reduce Motion fades the whole fan in together, already spread.
    func playEntrance(reducingMotion: Bool) {
        guard !reducingMotion else {
            tuckedCards.removeAll()
            setNeedsLayout()
            layoutIfNeeded()
            UIView.animate(withDuration: 0.3, delay: 0, options: [.allowUserInteraction]) {
                [self.left, self.right, self.frontCard].forEach { $0.alpha = 1 }
            }
            return
        }

        // The front card appears first, in place.
        UIView.animate(withDuration: 0.3, delay: 0, options: [.allowUserInteraction]) {
            self.frontCard.alpha = 1
        }

        // Each rear card then fans out on a spring, the left one first, settling at its tilt.
        for (index, card) in [left, right].enumerated() {
            let delay = 0.15 + Double(index) * 0.11
            UIView.animate(withDuration: 0.22, delay: delay, options: [.allowUserInteraction]) {
                card.alpha = 1
            }
            UIView.animate(withDuration: 0.6, delay: delay, usingSpringWithDamping: 0.75,
                           initialSpringVelocity: 0, options: [.allowUserInteraction]) {
                self.tuckedCards.removeAll { $0 === card }
                self.setNeedsLayout()
                self.layoutIfNeeded()
            }
        }
    }
}
