//
//  WelcomeMediaItem.swift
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

/// One card in a grid, or one row in a list, of a page's built-in media.
///
/// ```swift
/// WelcomeMedia.grid([
///     WelcomeMediaItem(title: "Organize", subtitle: "Find your focus", systemImage: "square.grid.2x2"),
///     WelcomeMediaItem(title: "Share", subtitle: "Make it a team effort", systemImage: "person.2")
/// ])
/// ```
public struct WelcomeMediaItem {

    // MARK: - Public Properties

    /// The item's name, shown prominently.
    public var title: String

    /// A short description beneath the title, or `nil` for none.
    public var subtitle: String?

    /// The image illustrating the item, or `nil` for none. Grids tint template images with
    /// the item's accent color. Lists draw them in white. Original images keep their colors.
    public var image: UIImage?

    /// The item's accent color, or `nil` for the default. A grid uses it for template images,
    /// defaulting to the appearance's body color. A list uses it for the tile behind the
    /// image, defaulting to the flow's tint color.
    public var tintColor: UIColor?

    // MARK: - Creation

    /// Creates an item from an image.
    /// - Parameters:
    ///   - title: The item's name, shown prominently.
    ///   - subtitle: A short description beneath the title. Defaults to `nil`, for none.
    ///   - image: The image illustrating the item. Defaults to `nil`, for none.
    ///   - tintColor: The item's accent color. Defaults to `nil`, for the grid or list's default.
    public init(title: String, subtitle: String? = nil, image: UIImage? = nil, tintColor: UIColor? = nil) {
        self.title = title
        self.subtitle = subtitle
        self.image = image
        self.tintColor = tintColor
    }

    /// Creates an item illustrated by an SF Symbol.
    /// - Parameters:
    ///   - title: The item's name, shown prominently.
    ///   - subtitle: A short description beneath the title. Defaults to `nil`, for none.
    ///   - systemImage: The name of the SF Symbol illustrating the item.
    ///   - tintColor: The item's accent color. Defaults to `nil`, for the grid or list's default.
    public init(title: String, subtitle: String? = nil, systemImage: String, tintColor: UIColor? = nil) {
        self.init(title: title, subtitle: subtitle, image: UIImage(systemName: systemImage), tintColor: tintColor)
    }
}
