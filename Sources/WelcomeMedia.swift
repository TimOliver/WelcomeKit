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

/// Creates the media view displayed above a page's text.
/// The factory runs once per page for each presentation of the flow.
@MainActor
public struct WelcomeMedia {

    // MARK: - Internal Properties

    /// Creates the page's media view. Built-in media styles itself from the flow's appearance.
    private let factory: (WelcomeAppearance) -> any WelcomeMediaView

    // MARK: - Creation

    /// Creates a media configuration from a view factory.
    /// - Parameter makeView: Returns the configured media view. Called once for each presentation of the page.
    public init(_ makeView: @escaping () -> any WelcomeMediaView) {
        factory = { _ in makeView() }
    }

    /// Creates a media configuration whose view is styled from the flow's appearance.
    /// - Parameter factory: Returns the configured media view for an appearance.
    init(styledBy factory: @escaping (WelcomeAppearance) -> any WelcomeMediaView) {
        self.factory = factory
    }

    /// Creates the page's media view.
    /// - Parameter appearance: The flow's appearance, which built-in media uses for its colors.
    /// - Returns: A new media view.
    func makeView(appearance: WelcomeAppearance) -> any WelcomeMediaView {
        factory(appearance)
    }

    /// Creates the page's media view with the default appearance.
    /// - Returns: A new media view.
    func makeView() -> any WelcomeMediaView {
        factory(WelcomeAppearance())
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

    // MARK: - Grid Media

    /// Creates a grid of cards, each showing an image above a title and subtitle, filled in
    /// reading order. The first time the page settles, the cards zoom and fade in, starting
    /// from the leading corner and spreading across the grid in a diagonal wave.
    /// The cards use the appearance's secondary background color, with titles in its title
    /// color and subtitles and untinted images in its body color.
    /// - Parameters:
    ///   - items: The cards to display, in reading order.
    ///   - columns: How many cards sit side by side. Defaults to 2. Rows hold this many cards,
    ///     except the last, whose cards sit at the leading edge.
    /// - Returns: A media configuration that creates the grid for the page.
    public static func grid(_ items: [WelcomeMediaItem], columns: Int = 2) -> WelcomeMedia {
        WelcomeMedia(styledBy: { appearance in
            WelcomeGridMediaView(items: items, columns: columns, appearance: appearance)
        })
    }

    // MARK: - List Media

    /// Creates a vertical list of rows, each showing an image on a tinted tile beside a title
    /// and subtitle. The first time the page settles, each row's background grows from its
    /// leading edge one after another, while its content fades in.
    /// The rows use the appearance's secondary background color, with titles in its title
    /// color and subtitles in its body color. Each tile uses its item's tint color, or the
    /// flow's tint color by default.
    /// - Parameter items: The rows to display, from top to bottom.
    /// - Returns: A media configuration that creates the list for the page.
    public static func list(_ items: [WelcomeMediaItem]) -> WelcomeMedia {
        WelcomeMedia(styledBy: { appearance in
            WelcomeListMediaView(items: items, appearance: appearance)
        })
    }
}
