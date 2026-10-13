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

/// Creates and sizes a custom media view displayed above a page's text.
/// Each content view receives a fresh media view. All callbacks run on the main actor.
@MainActor
public struct WelcomeMedia {

    // MARK: - Internal Properties

    /// Creates the media view when its containing page content view is built.
    let makeView: () -> UIView

    /// Measures the media view's height for the available width, in points.
    let preferredHeight: (UIView, CGFloat) -> CGFloat

    /// Starts media activity when the containing page has settled and the controller is visible.
    let didBecomeActive: (UIView) -> Void

    /// Stops media activity when the page becomes inactive or the flow finishes.
    let didResignActive: (UIView) -> Void

    // MARK: - Creation

    /// Creates a media configuration with host-defined sizing and lifecycle callbacks.
    /// Text-bearing media should measure its layout at the supplied width instead of scaling down its text.
    /// For a view that implements `sizeThatFits(_:)`, return that method's height for the supplied width.
    /// WelcomeKit assigns the resulting frame; the media view lays out its own children in `layoutSubviews()`.
    /// - Parameters:
    ///   - makeView: Returns a new, configured view each time the page content is built.
    ///   - preferredHeight: Receives the created view and its available width, and returns its height in points.
    ///     Called during page layout, including when the available width or Dynamic Type size changes.
    ///   - didBecomeActive: Called after the page settles while the controller is visible.
    ///     Use this to start playback or animations. Defaults to doing nothing.
    ///   - didResignActive: Called when the active page starts transitioning, the controller disappears,
    ///     or the flow finishes. Use this to stop playback or animations. Defaults to doing nothing.
    public init(
        makeView: @escaping () -> UIView,
        preferredHeight: @escaping (UIView, CGFloat) -> CGFloat,
        didBecomeActive: @escaping (UIView) -> Void = { _ in },
        didResignActive: @escaping (UIView) -> Void = { _ in }
    ) {
        self.makeView = makeView
        self.preferredHeight = preferredHeight
        self.didBecomeActive = didBecomeActive
        self.didResignActive = didResignActive
    }

    // MARK: - Image Media

    /// Creates an aspect-fit image view sized to the image's natural aspect ratio.
    /// - Parameters:
    ///   - image: The image to display above the page's text.
    ///   - accessibilityLabel: The image's spoken description. Defaults to `nil`, treating the image as decorative.
    /// - Returns: A media configuration that creates and sizes a new image view for each content view.
    public static func image(_ image: UIImage, accessibilityLabel: String? = nil) -> WelcomeMedia {
        WelcomeMedia(makeView: {
            let view = UIImageView(image: image)
            view.contentMode = .scaleAspectFit
            view.isAccessibilityElement = accessibilityLabel != nil
            view.accessibilityLabel = accessibilityLabel
            return view
        }, preferredHeight: { _, width in
            // Preserve the original aspect ratio without dividing by an invalid image width.
            guard image.size.width > 0 else { return 0 }
            return width * image.size.height / image.size.width
        })
    }
}
