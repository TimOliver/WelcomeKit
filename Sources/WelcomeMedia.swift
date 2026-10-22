//
//  WelcomeMedia.swift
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

/// A view displayed above a page's text. Conforming views measure themselves for the
/// available width and can respond when their page becomes active or inactive.
/// WelcomeKit assigns the view's frame; the view lays out its own children in `layoutSubviews()`.
@MainActor
public protocol WelcomeMediaView: UIView {

    /// Returns the view's height for the supplied width, in points.
    /// Called during page layout, including when the available width or Dynamic Type size changes.
    /// Text-bearing media should measure its layout at the supplied width instead of scaling down its text.
    /// The default implementation returns the height of `sizeThatFits(_:)` for the supplied width.
    func preferredHeight(forWidth width: CGFloat) -> CGFloat

    /// Returns the view's width when it sits above the page's text, in points.
    /// - Parameter width: The page's width, which is the widest the view may be.
    /// - Returns: The view's preferred width. WelcomeKit aligns a narrower view with the text at
    ///   the page's leading edge, which keeps it clear of Skip should a scrolling page lay out
    ///   into the navigation row. The default implementation uses the full width.
    func preferredWidth(fitting width: CGFloat) -> CGFloat

    /// The region occupied by the artwork or controls, in the view's local coordinates.
    /// Used by the default `contentIntersects(_:)` implementation after layout. The default is
    /// `bounds`; override it when the view has empty margins that can safely share the navigation
    /// row. Include any decoration that needs to stay clear.
    var contentBounds: CGRect { get }

    /// Whether the supplied rectangle overlaps artwork or controls that must stay clear of navigation.
    /// - Parameter rect: A navigation button's rectangle in this view's local coordinates.
    /// - Returns: `true` if placing the button there would obscure content. The default checks
    ///   `contentBounds`, preserving rectangular clearance for existing media views.
    /// WelcomeKit calls this after layout when deciding whether a tall page can rise beside Back
    /// or Skip. Override it for separate or irregular shapes whose combined bounding rectangle
    /// includes empty space. Include any desired shadow clearance. Use the media's resting layout,
    /// allowing for all positions of animated artwork; the page's entrance transform is excluded.
    /// This is a layout query, independent of the view's touch handling.
    func contentIntersects(_ rect: CGRect) -> Bool

    /// Returns the view's size when it sits beside the page's text, as on a phone in landscape.
    /// - Parameter size: The widest the view may be, and the height available without scrolling.
    /// - Returns: The view's preferred size. WelcomeKit caps the width at `size.width` and centers
    ///   narrower media in its column. A taller height is allowed; the page then scrolls.
    ///   The default implementation uses the full width and `preferredHeight(forWidth:)`.
    func preferredSize(fitting size: CGSize) -> CGSize

    /// The narrowest the view should be when it sits beside the page's text, in points.
    /// When the usual split between the columns leaves the media narrower than this, WelcomeKit
    /// widens the media's column at the text's expense, while keeping the text column readable.
    /// Use this for media whose content compresses poorly, such as a grid of labeled cards.
    /// The default implementation returns zero, which keeps the usual split.
    var minimumWidthBesideText: CGFloat { get }

    /// Called after the view's page settles while the controller is visible.
    /// Use this to start playback or animations. The default implementation does nothing.
    func didBecomeActive()

    /// Called when the active page starts transitioning, the controller disappears, or the flow finishes.
    /// Use this to stop playback or animations. The default implementation does nothing.
    func didResignActive()
}

public extension WelcomeMediaView {

    /// Measures the view with an unbounded height at the supplied width.
    func preferredHeight(forWidth width: CGFloat) -> CGFloat {
        sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height
    }

    func preferredWidth(fitting width: CGFloat) -> CGFloat {
        width
    }

    var contentBounds: CGRect { bounds }

    func contentIntersects(_ rect: CGRect) -> Bool {
        contentBounds.intersects(rect)
    }

    func preferredSize(fitting size: CGSize) -> CGSize {
        CGSize(width: size.width, height: preferredHeight(forWidth: size.width))
    }

    var minimumWidthBesideText: CGFloat { 0 }

    func didBecomeActive() {}

    func didResignActive() {}
}

/// Creates the media view displayed above a page's text.
/// The factory runs once per page for each presentation of the flow.
@MainActor
public struct WelcomeMedia {

    // MARK: - Internal Properties

    /// Creates the page's media view.
    let makeView: () -> any WelcomeMediaView

    // MARK: - Creation

    /// Creates a media configuration from a view factory.
    /// - Parameter makeView: Returns the configured media view. Called once for each presentation of the page.
    public init(_ makeView: @escaping () -> any WelcomeMediaView) {
        self.makeView = makeView
    }

    // MARK: - Image Media

    /// Creates an aspect-fit image view whose height follows the image's natural aspect ratio.
    /// - Parameters:
    ///   - image: The image to display above the page's text.
    ///   - accessibilityLabel: The image's spoken description. Defaults to `nil`, treating the image as decorative.
    /// - Returns: A media configuration that creates and sizes an image view for the page.
    public static func image(_ image: UIImage, accessibilityLabel: String? = nil) -> WelcomeMedia {
        WelcomeMedia { WelcomeImageView(image: image, accessibilityLabel: accessibilityLabel) }
    }
}

/// An aspect-fit image view sized to its image's aspect ratio at the available width.
@MainActor
internal final class WelcomeImageView: UIImageView, WelcomeMediaView {

    // MARK: - View Creation

    /// Creates an image view that is accessible only when it has a description.
    /// - Parameters:
    ///   - image: The image to display.
    ///   - accessibilityLabel: The spoken description, or `nil` for a decorative image.
    init(image: UIImage, accessibilityLabel: String?) {
        super.init(image: image)

        // Fit the image within its frame, and expose it to VoiceOver only when it has a description.
        contentMode = .scaleAspectFit
        isAccessibilityElement = accessibilityLabel != nil
        self.accessibilityLabel = accessibilityLabel
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(image:accessibilityLabel:).")
    }

    // MARK: - Media Sizing

    /// Preserves the image's aspect ratio without dividing by an invalid image width.
    func preferredHeight(forWidth width: CGFloat) -> CGFloat {
        guard let image = image, image.size.width > 0 else { return 0 }
        return width * image.size.height / image.size.width
    }

    /// Beside the text, scales the image to fit both the column and the screen's height.
    func preferredSize(fitting size: CGSize) -> CGSize {
        guard let image = image, image.size.width > 0, image.size.height > 0 else { return .zero }
        let scale = min(size.width / image.size.width, size.height / image.size.height)
        return CGSize(width: image.size.width * scale, height: image.size.height * scale)
    }
}
