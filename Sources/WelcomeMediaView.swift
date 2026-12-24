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

/// A view displayed above or beside a page's text. Conforming views measure themselves for the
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

    /// Whether a wrapped plain-text paragraph can share its unused trailing space between the outer margins.
    /// This moves the two columns towards each other by up to 8 points each without changing
    /// their widths. Pages with switch rows keep their full gap. Only lists opt in by default.
    var allowsColumnBalancing: Bool { get }

    /// Called after the view's page settles while the controller is visible.
    /// Use this to start playback or animations. The default implementation does nothing.
    func didBecomeActive()

    /// Called when the active page starts transitioning, the controller disappears, or the flow finishes.
    /// Use this to stop playback or animations. The default implementation does nothing.
    func didResignActive()

    /// Called once, just after WelcomeKit creates the view, so it can hide the content its
    /// entrance will reveal. The page may be swiped partly into view before its entrance plays,
    /// so hide the content here rather than when the entrance starts.
    /// WelcomeKit skips this, and the entrance with it, while VoiceOver is running.
    /// Change only properties that leave the view's measurements alone, such as alpha and
    /// transforms, since WelcomeKit may measure the view at any time.
    /// The default implementation does nothing, leaving the view without an entrance.
    func prepareForEntrance()

    /// Called once for a prepared view, as its page first comes into view, to
    /// reveal the content hidden by `prepareForEntrance()`. While the user drags, that's once
    /// 60% of the page is on screen, even if they then let it slide back. A released swipe,
    /// Continue, or Back calls it about 80% of the way through the page's travel, and a page
    /// that arrives without moving, such as with Reduce Motion, calls it as the page settles.
    /// On the first page, this coincides with the flow's own entrance, which fades the whole
    /// view in. This can come before `didBecomeActive()`, which waits for the page to settle.
    /// The view's layout is current when this is called. WelcomeKit doesn't interrupt the
    /// animation if the page changes before it finishes, so let it complete, or end it in
    /// `didResignActive()`.
    /// - Parameter reducingMotion: Whether Reduce Motion is on. When it is, reveal the content
    ///   without movement, such as with a short fade.
    /// The default implementation does nothing.
    func playEntrance(reducingMotion: Bool)
}

/// Default sizing and lifecycle behaviour for static media.
public extension WelcomeMediaView {

    /// Takes the full width, measuring the view with an unbounded height at that width.
    func preferredSize(fitting size: CGSize, placement: WelcomeMediaPlacement) -> CGSize {
        let height = sizeThatFits(CGSize(width: size.width, height: .greatestFiniteMagnitude)).height
        return CGSize(width: size.width, height: height)
    }

    /// Treats the entire view as occupied unless the media describes a more precise shape.
    func contentIntersects(_ rect: CGRect) -> Bool {
        bounds.intersects(rect)
    }

    /// Accepts the default column width without requesting more room from the text.
    var minimumWidthBesideText: CGFloat { 0 }

    /// Preserve the requested spacing unless the media opts in.
    var allowsColumnBalancing: Bool { false }

    /// Static media has no playback to start when its page settles.
    func didBecomeActive() {}

    /// Static media needs no cleanup when the page is left.
    func didResignActive() {}

    /// Leaves media visible unless it opts into a custom entrance.
    func prepareForEntrance() {}

    /// Media without a prepared entrance is already in its resting state.
    func playEntrance(reducingMotion: Bool) {}
}
