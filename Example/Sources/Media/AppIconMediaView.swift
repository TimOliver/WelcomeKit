//
//  AppIconMediaView.swift
//  WelcomeKitExample
//
//  Copyright 2026 Tim Oliver. All rights reserved.
//

import UIKit
import WelcomeKit

/// Aligns the example's app icon with the leading edge of the welcome page's text.
@MainActor
final class AppIconMediaView: UIView, WelcomeMediaView {

    // MARK: - Private Properties

    /// The icon's side length above the text, in points.
    private static let side: CGFloat = 148

    /// The largest the icon grows beside the text in landscape, where it has a column to itself.
    private static let sideBySideMaximumSide: CGFloat = 200

    /// The app icon with its Liquid Glass finish, exported from `AppIcon.icon` with its corners
    /// already rounded. UIKit can't load the layered icon itself, so the example bundles this
    /// image; the example's README has the command that exports it again when the icon changes.
    private let icon = UIImageView(image: UIImage(named: "AppIconArtwork"))

    // MARK: - View Creation

    /// Creates the icon container and its surrounding accent glow.
    override init(frame: CGRect) {
        super.init(frame: frame)

        // Surround the icon with a soft, evenly spread accent glow.
        addSubview(icon)
        icon.layer.shadowColor = ExampleTheme.accent.resolvedColor(with: traitCollection).cgColor
        icon.layer.shadowOpacity = 0.2
        icon.layer.shadowRadius = 32
        icon.layer.shadowOffset = .zero

        // Expose the illustration as one image, without its decorative subviews.
        isAccessibilityElement = true
        accessibilityLabel = "WelcomeKit example app icon"
        accessibilityTraits = .image
    }

    /// The example creates its views in code.
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Appearance

    /// Resolves the glow's accent again when switching between Light and Dark Mode, since the
    /// layer holds a fixed color rather than following the traits itself.
    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) {
            icon.layer.shadowColor = ExampleTheme.accent.resolvedColor(with: traitCollection).cgColor
        }
    }

    // MARK: - View Sizing & Layout

    /// Places the icon at the leading edge, matching the text below it in either reading direction.
    /// The glow is drawn outside the view's bounds, so the region needs no extra room for it.
    override func layoutSubviews() {
        super.layoutSubviews()

        // The page sizes the view to the icon's preferred size, so fill the shorter dimension.
        let side = min(bounds.width, bounds.height)
        let x = effectiveUserInterfaceLayoutDirection == .rightToLeft ? bounds.width - side : 0
        icon.frame = CGRect(x: x, y: 0, width: side, height: side)
        icon.layer.shadowPath = UIBezierPath(roundedRect: icon.bounds, cornerRadius: side * 0.24).cgPath
    }

    /// Takes only the icon's own size, square within the space offered.
    ///
    /// Above the text, it reserves exactly the icon's height, so the title sits the page's standard
    /// gap below it, and only the icon's width, so a page short on height can rise into the
    /// navigation row without meeting Skip. Beside the text in landscape, it grows larger but stays
    /// within the column and the screen's height, sitting centered in its column.
    func preferredSize(fitting size: CGSize, placement: WelcomeMediaPlacement) -> CGSize {
        let maximum = placement == .aboveText ? Self.side : Self.sideBySideMaximumSide
        let side = max(0, min(maximum, size.width, size.height))
        return CGSize(width: side, height: side)
    }
}
