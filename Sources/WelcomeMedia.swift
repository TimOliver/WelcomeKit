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

/// Creates the media view displayed above or beside a page's text.
/// A controller builds each page once and reuses its media when the page reappears.
@MainActor
public struct WelcomeMedia {

    // MARK: - Internal Properties

    /// Creates the page's media view. Built-in media styles itself from the flow's appearance.
    private let factory: (WelcomeAppearance) -> any WelcomeMediaView

    // MARK: - Creation

    /// Creates a media configuration from a view factory.
    /// - Parameter makeView: Returns a fresh view when the controller builds the page.
    public init(_ makeView: @escaping () -> any WelcomeMediaView) {
        factory = { _ in makeView() }
    }

    /// Creates a media configuration whose view is styled from the flow's appearance, as the
    /// built-in media is. Use this to build a `WelcomeGridView` or `WelcomeListView` with your
    /// own content, or any media that should match the flow's colors.
    /// - Parameter makeView: Returns a fresh view with the flow's appearance when the controller builds the page.
    public init(styledBy makeView: @escaping (WelcomeAppearance) -> any WelcomeMediaView) {
        factory = makeView
    }

    /// Creates the page's media view, styled from the flow's appearance.
    func makeView(appearance: WelcomeAppearance) -> any WelcomeMediaView {
        factory(appearance)
    }

    // MARK: - Image Media

    /// Creates an aspect-fit image view whose height follows the image's natural aspect ratio.
    /// - Parameters:
    ///   - image: The image to display above or beside the page's text.
    ///   - accessibilityLabel: The image's spoken description. Defaults to `nil`, treating the image as decorative.
    /// - Returns: A media configuration that creates and sizes an image view for the page.
    public static func image(_ image: UIImage, accessibilityLabel: String? = nil) -> WelcomeMedia {
        WelcomeMedia { WelcomeImageView(image: image, accessibilityLabel: accessibilityLabel) }
    }

    /// Shows square app artwork with continuous corners, a soft shadow in Light Mode
    /// and a tinted glow in Dark Mode. Supply a flattened image from your asset catalog.
    /// - Parameters:
    ///   - image: The icon artwork. WelcomeKit clips it to the icon shape.
    ///   - glowColor: The glow in Dark Mode. Defaults to the flow's tint, inherited
    ///     from the host when the appearance doesn't specify one.
    ///   - accessibilityLabel: A spoken description. Omit it for decorative artwork.
    ///   - maximumSide: The maximum width and height above the text, in points.
    ///   - maximumSideBesideText: The maximum width and height beside the text, in points.
    public static func appIcon(_ image: UIImage, glowColor: UIColor? = nil,
                               accessibilityLabel: String? = nil, maximumSide: CGFloat = 148,
                               maximumSideBesideText: CGFloat = 200) -> WelcomeMedia {
        WelcomeMedia(styledBy: { appearance in
            WelcomeAppIconView(image: image, glowColor: glowColor ?? appearance.tintColor,
                               accessibilityLabel: accessibilityLabel, maximumSide: maximumSide,
                               maximumSideBesideText: maximumSideBesideText)
        })
    }

    // MARK: - Grid Media

    /// Creates a grid of cards, each showing an image above a title and subtitle, filled in
    /// reading order. As the page first arrives, the cards zoom and fade in, starting
    /// from the leading corner and spreading across the grid in a diagonal wave.
    /// The cards use the appearance's secondary background color, with titles in its title
    /// color and subtitles in its body color. Template images use the item's tint or the body color.
    /// - Parameters:
    ///   - items: The cards to display, in reading order.
    ///   - columns: How many cards sit side by side. Defaults to 2. Rows hold this many cards,
    ///     except the last, whose cards sit at the leading edge.
    /// - Returns: A media configuration that creates the grid for the page.
    public static func grid(_ items: [WelcomeMediaItem], columns: Int = 2) -> WelcomeMedia {
        WelcomeMedia(styledBy: { appearance in
            WelcomeGridView(cells: items.map { WelcomeCell(content: WelcomeGridItemView(item: $0, appearance: appearance)) },
                            columns: columns, appearance: appearance)
        })
    }

    /// Creates a grid of cards around your own content views, filled in reading order, with the
    /// same entrance as the built-in grid. Each cell can set its card's fill and corner radius,
    /// defaulting to the appearance's secondary background color and the grid's corners.
    ///
    /// These cells contain live views. For a configuration shared by multiple pages or
    /// controllers, create fresh cells inside `WelcomeMedia(styledBy:)` for each instance.
    /// - Parameters:
    ///   - cells: The cards, in reading order.
    ///   - columns: How many cards sit side by side. Defaults to 2.
    /// - Returns: A media configuration that creates the grid for the page.
    public static func grid(_ cells: [WelcomeCell], columns: Int = 2) -> WelcomeMedia {
        WelcomeMedia(styledBy: { appearance in
            WelcomeGridView(cells: cells, columns: columns, appearance: appearance)
        })
    }

    // MARK: - List Media

    /// Creates a vertical list of rows, each showing an image on a tinted tile beside a title
    /// and subtitle. As the page first arrives, each row's background grows from its
    /// leading edge one after another, while its content fades in.
    /// The rows use the appearance's secondary background color, with titles in its title
    /// color and subtitles in its body color. Each tile uses its item's tint color, or the
    /// flow's tint color by default.
    /// - Parameter items: The rows to display, from top to bottom.
    /// - Returns: A media configuration that creates the list for the page.
    public static func list(_ items: [WelcomeMediaItem]) -> WelcomeMedia {
        WelcomeMedia(styledBy: { appearance in
            WelcomeListView(cells: items.map { WelcomeCell(content: WelcomeListItemView(item: $0, appearance: appearance)) },
                            appearance: appearance)
        })
    }

    /// Creates a list of rows around your own content views, with the same entrance as the
    /// built-in list. Each cell can set its row's fill and corner radius, defaulting to the
    /// appearance's secondary background color and the list's corners.
    ///
    /// These cells contain live views. For a configuration shared by multiple pages or
    /// controllers, create fresh cells inside `WelcomeMedia(styledBy:)` for each instance.
    /// - Parameter cells: The rows, from top to bottom.
    /// - Returns: A media configuration that creates the list for the page.
    public static func list(_ cells: [WelcomeCell]) -> WelcomeMedia {
        WelcomeMedia(styledBy: { appearance in
            WelcomeListView(cells: cells, appearance: appearance)
        })
    }
}
