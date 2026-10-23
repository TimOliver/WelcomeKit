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
