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

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - View Sizing & Layout

    /// Fits the three cards within the media region and angles the rear cards outward.
    override func layoutSubviews() {
        super.layoutSubviews()

        // Preserve the card aspect ratio as the available media size changes. The cards are
        // tall and narrow, so they read as cards rather than tiles on wide layouts.
        let height = min(bounds.height * Self.cardHeightShare, bounds.width / Self.fanWidthRatio)
        let width = height * Self.cardAspectRatio

        // Size through bounds rather than frame, so the rear cards' rotation doesn't distort them.
        for card in [left, right, frontCard] {
            card.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        }

        // Spread the rear cards to either side and slightly lower, with the front card raised between them.
        left.center = CGPoint(x: bounds.midX - width * 0.62, y: bounds.midY + height * 0.06)
        right.center = CGPoint(x: bounds.midX + width * 0.62, y: bounds.midY + height * 0.06)
        frontCard.center = CGPoint(x: bounds.midX, y: bounds.midY - height * 0.06)

        // Tilt the rear cards outward by 12 degrees.
        left.transform = CGAffineTransform(rotationAngle: -.pi / 15)
        right.transform = CGAffineTransform(rotationAngle: .pi / 15)
    }

    /// Reserves a region proportional to the page width, capped on wide layouts.
    /// Beside the text, the fan fits the column's height as well as its width.
    func preferredSize(fitting size: CGSize, placement: WelcomeMediaPlacement) -> CGSize {
        // Above the text the height is unlimited, so only the width and the cap apply.
        let height = min(size.width * 0.72, 240, size.height)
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
        let cards = left.frame.union(right.frame).union(frontCard.frame)
        let shadows = cards.offsetBy(dx: 0, dy: 10).insetBy(dx: -14, dy: -14)
        return cards.union(shadows)
    }

    /// Checks each tilted card separately, so Back can occupy the fan's empty upper corners.
    /// Include the shadows in the check to leave a little breathing room around the artwork.
    func contentIntersects(_ rect: CGRect) -> Bool {
        [left, right, frontCard].contains { card in
            card.contentIntersects(rect)
        }
    }
}
