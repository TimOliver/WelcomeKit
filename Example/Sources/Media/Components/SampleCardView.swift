//
//  SampleCardView.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit

/// A decorative project card composed of a gradient, symbol, and fixed artwork typography.
@MainActor
final class SampleCardView: UIView {

    // MARK: - Private Properties

    /// The diagonal background gradient beneath the card artwork.
    private let gradient = CAGradientLayer()

    /// The project's display title at the bottom of the card.
    private let titleLabel = UILabel()

    /// The short uppercase tagline beneath the title.
    private let subtitleLabel = UILabel()

    /// The SF Symbol used as the card's central illustration.
    private let symbolView: UIImageView

    /// The gradient's colors, kept so they can be resolved again when the appearance changes.
    private let colors: [UIColor]

    // MARK: - View Creation

    /// Creates a project card without requiring a bundled image asset.
    /// - Parameters:
    ///   - title: The project's title.
    ///   - subtitle: The tagline displayed beneath the title.
    ///   - colors: The colors used by the diagonal background gradient.
    ///   - symbol: The SF Symbol name used for the card illustration.
    init(title: String, subtitle: String, colors: [UIColor], symbol: String) {
        symbolView = UIImageView(image: UIImage(systemName: symbol))
        self.colors = colors
        super.init(frame: .zero)

        // A border and drop shadow separate overlapping cards from one another.
        layer.cornerRadius = 9
        layer.borderColor = UIColor.white.withAlphaComponent(0.9).cgColor
        layer.borderWidth = 1.5
        layer.shadowColor = UIColor.black.cgColor
        layer.shadowRadius = 14
        layer.shadowOpacity = 0.35
        layer.shadowOffset = CGSize(width: 0, height: 10)

        // Fill the card with a diagonal gradient, rounded to match its border.
        updateGradientColors()
        gradient.startPoint = CGPoint(x: 0, y: 0)
        gradient.endPoint = CGPoint(x: 1, y: 1)
        gradient.cornerRadius = 9
        layer.insertSublayer(gradient, at: 0)

        // Draw the illustration in slightly translucent white, scaled without distortion.
        symbolView.tintColor = UIColor.white.withAlphaComponent(0.86)
        symbolView.contentMode = .scaleAspectFit

        // These labels form part of the illustration; the parent supplies its accessible description.
        titleLabel.text = title
        titleLabel.font = .systemFont(ofSize: 23, weight: .black)
        titleLabel.adjustsFontSizeToFitWidth = true
        titleLabel.minimumScaleFactor = 0.5
        titleLabel.textColor = .white

        subtitleLabel.text = subtitle.uppercased()
        subtitleLabel.font = .systemFont(ofSize: 8, weight: .semibold)
        subtitleLabel.adjustsFontSizeToFitWidth = true
        subtitleLabel.minimumScaleFactor = 0.5
        subtitleLabel.textColor = .white

        // Add the artwork above the gradient layer.
        [symbolView, titleLabel, subtitleLabel].forEach(addSubview)
    }

    /// Each card needs the sample's text, colors and symbol at creation.
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Appearance

    /// Resolves the gradient's colors again when switching between Light and Dark Mode, since
    /// the layer holds fixed colors rather than following the traits itself.
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) {
            updateGradientColors()
        }
    }

    /// Fills the gradient with its colors as they appear in the current traits, without animating.
    private func updateGradientColors() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        gradient.colors = colors.map { $0.resolvedColor(with: traitCollection).cgColor }
        CATransaction.commit()
    }

    // MARK: - View Sizing & Layout

    /// Updates the background, shadow, and artwork to match the card's current size.
    override func layoutSubviews() {
        super.layoutSubviews()

        // Resize the gradient and give the shadow an explicit path, so it isn't derived from the content.
        gradient.frame = bounds
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: 9).cgPath

        // Center the symbol horizontally in the upper part, and pin the title and tagline near the bottom.
        symbolView.frame = CGRect(x: bounds.width * 0.18, y: bounds.height * 0.15,
                                  width: bounds.width * 0.64, height: bounds.height * 0.45)
        titleLabel.frame = CGRect(x: 12, y: bounds.height - 54, width: bounds.width - 24, height: 30)
        subtitleLabel.frame = CGRect(x: 12, y: bounds.height - 23, width: bounds.width - 24, height: 12)
    }

    /// Tests a rectangle in the fan's coordinates against this card and its shadow.
    /// Using the tilted outline preserves empty space that its rectangular frame would include.
    /// - Parameters:
    ///   - rect: The rectangle in the fan's coordinates.
    ///   - center: The card's resting center in the fan, which may differ from its current
    ///     center while the fan's entrance plays.
    ///   - transform: The card's resting tilt.
    /// - Returns: `true` if the rectangle overlaps the card or its shadow at rest.
    func contentIntersects(_ rect: CGRect, center: CGPoint, transform: CGAffineTransform) -> Bool {
        guard !rect.isEmpty, !bounds.isEmpty else { return false }

        // Expand in the card's own coordinates, where the shadow's offset and radius are defined.
        let shadow = bounds.offsetBy(dx: layer.shadowOffset.width, dy: layer.shadowOffset.height)
            .insetBy(dx: -layer.shadowRadius, dy: -layer.shadowRadius)
        let outline = bounds.union(shadow)
        let corners = [CGPoint(x: outline.minX, y: outline.minY),
                       CGPoint(x: outline.maxX, y: outline.minY),
                       CGPoint(x: outline.maxX, y: outline.maxY),
                       CGPoint(x: outline.minX, y: outline.maxY)].map { point in
            let rotated = CGPoint(x: point.x - bounds.midX, y: point.y - bounds.midY).applying(transform)
            return CGPoint(x: center.x + rotated.x, y: center.y + rotated.y)
        }
        let rectCorners = [CGPoint(x: rect.minX, y: rect.minY),
                           CGPoint(x: rect.maxX, y: rect.minY),
                           CGPoint(x: rect.maxX, y: rect.maxY),
                           CGPoint(x: rect.minX, y: rect.maxY)]

        // Two rectangles overlap only if their projections overlap along each edge's normal.
        // Work directly from the card's layout, without including the fan's entrance animation.
        let axes = [CGPoint(x: 1, y: 0), CGPoint(x: 0, y: 1),
                    CGPoint(x: -transform.b, y: transform.a),
                    CGPoint(x: -transform.d, y: transform.c)]
        return axes.allSatisfy { axis in
            let cardProjection = corners.map { $0.x * axis.x + $0.y * axis.y }
            let rectProjection = rectCorners.map { $0.x * axis.x + $0.y * axis.y }
            return cardProjection.max()! > rectProjection.min()! &&
                rectProjection.max()! > cardProjection.min()!
        }
    }
}
