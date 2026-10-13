//
//  WelcomeHostingCell.swift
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

/// Owns the content view for a displayed page and tears down its media before reuse.
internal final class WelcomeHostingCell: UICollectionViewCell {

    /// The page content currently installed in this cell.
    private(set) var pageContent: WelcomePageContentView?

    /// Replaces the previous page content and fills the cell with the new content.
    /// - Parameter content: A fresh content view configured with the flow's current answers.
    func host(_ content: WelcomePageContentView) {
        // Media must stop before its content view leaves the hierarchy.
        pageContent?.deactivate()
        pageContent?.removeFromSuperview()
        pageContent = content

        contentView.addSubview(content)
        content.frame = contentView.bounds
        setNeedsLayout()
    }

    /// Resizes the hosted page whenever the collection view changes the cell's viewport.
    override func layoutSubviews() {
        super.layoutSubviews()

        pageContent?.frame = contentView.bounds
    }

    /// Removes the previous page so reused cells cannot retain active media or stale answers.
    override func prepareForReuse() {
        super.prepareForReuse()

        pageContent?.deactivate()
        pageContent?.removeFromSuperview()
        pageContent = nil
    }
}
