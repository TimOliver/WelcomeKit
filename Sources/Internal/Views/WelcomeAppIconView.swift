//
//  WelcomeAppIconView.swift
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

/// Clips only the artwork so the shadow and glow can extend beyond its edges.
@MainActor
internal final class WelcomeAppIconView: UIView, WelcomeMediaView {

    private let artwork: UIImageView
    private let glowColor: UIColor?
    private let maximumSide: CGFloat
    private let maximumSideBesideText: CGFloat

    init(image: UIImage, glowColor: UIColor?, accessibilityLabel: String?,
         maximumSide: CGFloat, maximumSideBesideText: CGFloat) {
        artwork = UIImageView(image: image)
        self.glowColor = glowColor
        self.maximumSide = maximumSide
        self.maximumSideBesideText = maximumSideBesideText
        super.init(frame: .zero)

        artwork.contentMode = .scaleAspectFit
        artwork.clipsToBounds = true
        artwork.layer.cornerCurve = .continuous
        addSubview(artwork)
        isAccessibilityElement = accessibilityLabel != nil
        self.accessibilityLabel = accessibilityLabel
        accessibilityTraits = .image
        updateShadow()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Create app icon media with WelcomeMedia.appIcon(_:).")
    }

    // MARK: - Appearance

    override func tintColorDidChange() {
        super.tintColorDidChange()
        if glowColor == nil { updateShadow() }
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        if traitCollection.hasDifferentColorAppearance(comparedTo: previousTraitCollection) {
            updateShadow()
        }
    }

    private func updateShadow() {
        let dark = traitCollection.userInterfaceStyle == .dark
        let color: UIColor = dark ? (glowColor ?? tintColor) : .black
        layer.shadowColor = color.resolvedColor(with: traitCollection).cgColor
        layer.shadowOpacity = dark ? 0.26 : 0.14
        layer.shadowRadius = dark ? 26 : 9
        layer.shadowOffset = dark ? .zero : CGSize(width: 0, height: 4)
    }

    // MARK: - Sizing and Layout

    func preferredSize(fitting size: CGSize, placement: WelcomeMediaPlacement) -> CGSize {
        let limit = placement == .aboveText ? maximumSide : maximumSideBesideText
        let side = max(0, min(limit, size.width, size.height))
        return CGSize(width: side, height: side)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        artwork.frame = bounds
        let radius = min(bounds.width, bounds.height) * 0.2237
        artwork.layer.cornerRadius = radius
        layer.shadowPath = UIBezierPath(roundedRect: bounds, cornerRadius: radius).cgPath
    }
}
