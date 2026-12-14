//
//  AppTileView.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit

/// A neutral app tile with a gradient and a native symbol, kept inside the example target.
@MainActor
final class AppTileView: UIView {

    // MARK: - Private Properties

    /// The diagonal color transition beneath the app symbol.
    private let gradient = CAGradientLayer()

    /// A simple grid symbol that represents a collection of ideas.
    private let symbol = UIImageView(image: UIImage(systemName: "square.grid.2x2.fill"))

    // MARK: - View Creation

    /// Creates an app tile without requiring a bundled image asset.
    override init(frame: CGRect) {
        super.init(frame: frame)

        // Run the gradient diagonally from the top-left corner, behind the symbol.
        gradient.startPoint = CGPoint(x: 0, y: 0)
        gradient.endPoint = CGPoint(x: 1, y: 1)
        layer.insertSublayer(gradient, at: 0)

        // Draw the symbol in white, scaled to fit without distortion.
        symbol.tintColor = .white
        symbol.contentMode = .scaleAspectFit
        addSubview(symbol)
    }

    /// The tile builds its layers in code.
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Appearance

    /// Resolves the gradient's colors again when switching between Light and Dark Mode.
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) {
            setNeedsLayout()
        }
    }

    // MARK: - View Sizing & Layout

    /// Keeps the symbol centered inside the rounded gradient tile.
    override func layoutSubviews() {
        super.layoutSubviews()

        // Round the tile in proportion to its size, resolve its colors, and inset the symbol.
        let side = min(bounds.width, bounds.height)
        gradient.frame = bounds
        gradient.cornerRadius = side * 0.24
        gradient.colors = [UIColor.systemPurple.resolvedColor(with: traitCollection).cgColor,
                           ExampleTheme.accent.resolvedColor(with: traitCollection).cgColor]
        symbol.frame = bounds.insetBy(dx: side * 0.25, dy: side * 0.25)
    }
}
