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

/// Displays one of the controller's page content views. The controller owns the content
/// views for the life of the flow and decides when each one is active.
internal final class WelcomeHostingCell: UICollectionViewCell {

    /// The page content currently displayed in this cell, or `nil` after reuse.
    /// Reading the hierarchy avoids a stale reference once another cell hosts the same view.
    var pageContent: WelcomePageContentView? {
        contentView.subviews.first { $0 is WelcomePageContentView } as? WelcomePageContentView
    }

    /// Moves a page's content view into this cell, taking it from any pooled cell that displayed it earlier.
    /// - Parameter content: The content view for the page at this cell's index path.
    func host(_ content: WelcomePageContentView) {
        guard pageContent !== content else { return }

        pageContent?.removeFromSuperview()
        contentView.addSubview(content)
        content.frame = contentView.bounds
        setNeedsLayout()
    }

    /// Resizes the hosted page whenever the collection view changes the cell's viewport.
    override func layoutSubviews() {
        super.layoutSubviews()

        pageContent?.frame = contentView.bounds
    }

    /// Detaches the content view so the controller can host it in another cell later.
    override func prepareForReuse() {
        super.prepareForReuse()

        pageContent?.removeFromSuperview()
    }
}
