//
//  WelcomeMediaView.swift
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

/// Where a page places its media relative to its text.
public enum WelcomeMediaPlacement: Sendable {

    /// Above the text, in one column, as on a tall screen.
    case aboveText

    /// In its own column beside the text, as on a phone in landscape or in a wide sheet.
    case besideText
}

/// A view displayed above a page's text. Conforming views measure themselves for the
/// available space and can respond when their page becomes active or inactive.
/// WelcomeKit assigns the view's frame; the view lays out its own children in `layoutSubviews()`.
@MainActor
public protocol WelcomeMediaView: UIView {

    /// Returns the view's size where the page places it, in points.
    /// Called during page layout, including when the available space or Dynamic Type size changes,
    /// and when WelcomeKit measures pages to size its sheet. Text-bearing media should measure its
    /// layout at the supplied width instead of scaling down its text.
    /// - Parameters:
    ///   - size: The widest the view may be, and the most height it may take without the page
    ///     scrolling. Above the text, the height is unlimited. Beside the text, it's the height the
    ///     screen has available, or unlimited while WelcomeKit measures pages for its sheet.
    ///   - placement: Whether the view sits above the page's text or beside it.
    /// - Returns: The view's preferred size. WelcomeKit caps the width at `size.width`. Above the
    ///   text, a narrower view aligns with the text at the page's leading edge, which keeps it clear
    ///   of Skip should a scrolling page lay out into the navigation row. Beside the text, a
    ///   narrower view sits centered in its column, and a taller one makes the page scroll.
    ///   The default implementation uses the full width and the height of `sizeThatFits(_:)` at
    ///   that width, in either placement.
    func preferredSize(fitting size: CGSize, placement: WelcomeMediaPlacement) -> CGSize

    /// Whether the supplied rectangle overlaps artwork or controls that must stay clear of navigation.
    /// - Parameter rect: A navigation button's rectangle in this view's local coordinates.
    /// - Returns: `true` if placing the button there would obscure content. The default checks
    ///   `bounds`, so the whole view stays clear.
    /// WelcomeKit calls this after layout when deciding whether a tall page can rise beside Back
    /// or Skip. Override it when the view has empty margins, or separate or irregular shapes whose
    /// combined bounding rectangle includes empty space. Include any decoration or shadow that
    /// needs to stay clear. Use the media's resting layout, allowing for all positions of
    /// animated artwork; the page's entrance transform is excluded.
    /// This is a layout query, independent of the view's touch handling.
    func contentIntersects(_ rect: CGRect) -> Bool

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

/// Default values for the WelcomeMediaView protocol
public extension WelcomeMediaView {

    /// Takes the full width, measuring the view with an unbounded height at that width.
    func preferredSize(fitting size: CGSize, placement: WelcomeMediaPlacement) -> CGSize {
        let height = sizeThatFits(CGSize(width: size.width, height: .greatestFiniteMagnitude)).height
        return CGSize(width: size.width, height: height)
    }

    func contentIntersects(_ rect: CGRect) -> Bool {
        bounds.intersects(rect)
    }

    var minimumWidthBesideText: CGFloat { 0 }

    func didBecomeActive() {}

    func didResignActive() {}
}
