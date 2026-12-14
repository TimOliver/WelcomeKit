//
//  WelcomeImageView.swift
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

/// An aspect-fit image view sized to its image's aspect ratio at the available width.
@MainActor
internal final class WelcomeImageView: UIImageView, WelcomeMediaView {

    // MARK: - View Creation

    /// Creates an image view that is accessible only when it has a description. A `nil`
    /// accessibility label marks the image as decorative.
    init(image: UIImage, accessibilityLabel: String?) {
        super.init(image: image)

        // Fit the image within its frame, and expose it to VoiceOver only when it has a description.
        contentMode = .scaleAspectFit
        isAccessibilityElement = accessibilityLabel != nil
        self.accessibilityLabel = accessibilityLabel
    }

    /// Image media is created from the image and spoken description supplied by the page.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(image:accessibilityLabel:).")
    }

    // MARK: - Media Sizing

    /// Scales the image to fit the available width, and beside the text the screen's height as
    /// well, preserving its aspect ratio without dividing by an invalid image size. Above the
    /// text the height is unlimited, so the image always fills the width there.
    func preferredSize(fitting size: CGSize, placement: WelcomeMediaPlacement) -> CGSize {
        guard let image = image, image.size.width > 0, image.size.height > 0 else { return .zero }
        let scale = min(size.width / image.size.width, size.height / image.size.height)
        return CGSize(width: image.size.width * scale, height: image.size.height * scale)
    }
}
