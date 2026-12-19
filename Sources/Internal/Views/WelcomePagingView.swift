//
//  WelcomePagingView.swift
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

/// Pages horizontally between every page's content view, which it holds side by side for the life
/// of the flow, so nothing is removed mid-animation and each page keeps its own state.
///
/// It owns the page geometry, including reversed order in right-to-left interfaces, and reports
/// scrolling as a few page-level events. It is its own delegate, so nothing else may set `delegate`.
@MainActor
internal final class WelcomePagingView: UIScrollView, UIScrollViewDelegate {

    // MARK: - Events

    /// The user started dragging, possibly catching a swipe that was still decelerating.
    var onSwipeBegan: (() -> Void)?

    /// The user let go, and the pages will land on this page in the configured order.
    var onSwipeTargetChanged: ((Int) -> Void)?

    /// The pages moved, whether from a swipe, an animated transition, or a direct offset change.
    var onScroll: (() -> Void)?

    /// The pages came to rest after a swipe or a scrolling animation that UIKit ran itself.
    var onSettle: (() -> Void)?

    // MARK: - Pages

    /// Every page's view, in the configured order.
    let pages: [WelcomePageContentView]

    /// Whether pages run from right to left. The controller supplies its own view's direction,
    /// since a semantic override on that view doesn't reach its subviews.
    var isRightToLeft = false

    /// Only the page pulled beyond either end can draw outside its own viewport.
    private var overscrollingPage: WelcomePageContentView?

    // MARK: - Initialization

    /// Creates the pager with every page, in the configured order, added once.
    init(pages: [WelcomePageContentView]) {
        self.pages = pages
        super.init(frame: .zero)

        // Each page fills the viewport; vertical scrolling belongs to the page's own content view.
        backgroundColor = .clear
        isPagingEnabled = true
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        alwaysBounceVertical = false
        contentInsetAdjustmentBehavior = .never
        delegate = self

        // Add every page once, for the life of the flow.
        for page in pages {
            addSubview(page)
        }
    }

    /// A pager requires the complete, ordered collection of page views.
    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("Use init(pages:).")
    }

    // MARK: - Geometry

    /// The page at the center of the viewport, including how far it is through a transition.
    var position: CGFloat {
        position(atOffsetX: contentOffset.x)
    }

    /// The page closest to the center of the viewport.
    var nearestPage: Int {
        nearestPage(atOffsetX: contentOffset.x)
    }

    /// The page shown at a horizontal content offset, including how far it is between pages, as a
    /// fractional index in the configured order. Before layout, this is the first page.
    func position(atOffsetX offsetX: CGFloat) -> CGFloat {
        guard bounds.width > 0 else { return 0 }

        // Pages run in reverse in right-to-left interfaces, with the first page at the far end.
        let position = offsetX / bounds.width
        return isRightToLeft ? CGFloat(pages.count - 1) - position : position
    }

    /// The page closest to the center of the viewport at a horizontal content offset, clamped to
    /// a valid page index.
    func nearestPage(atOffsetX offsetX: CGFloat) -> Int {
        min(max(Int(position(atOffsetX: offsetX).rounded()), 0), pages.count - 1)
    }

    /// The content offset where a page, indexed in the configured order, fills the viewport.
    func offset(forPage index: Int) -> CGPoint {
        let slot = isRightToLeft ? pages.count - 1 - index : index
        return CGPoint(x: CGFloat(slot) * bounds.width, y: 0)
    }

    /// Shows a page, indexed in the configured order, immediately and without animation.
    func scroll(toPage index: Int) {
        contentOffset = offset(forPage: index)
    }

    /// Fills a frame in its superview and places each page side by side in reading order. Keeps
    /// the current offset; resizing restores the page separately.
    func layoutPages(in frame: CGRect, sheet: WelcomeSheetLayout, controls layout: WelcomeControlsLayout.Result) {
        isRightToLeft = sheet.isRightToLeft
        let arrangement = sheet.pageArrangement
        let margins = sheet.pageMargins


        // Assign only what has changed. Setting the content size, even to the same value, makes the
        // scroll view pull its offset back within bounds, which would cut short a rubber-band bounce
        // or a swipe's deceleration whenever a control update requests layout mid-scroll.
        if self.frame != frame {
            self.frame = frame
        }

        // Size every page to the viewport and place it in its reading-order slot.
        for (index, page) in pages.enumerated() {
            let pageFrame = CGRect(origin: offset(forPage: index), size: bounds.size)
            if page.frame != pageFrame {
                page.frame = pageFrame
            }

            // An overflowing page may use the navigation row as long as it clears the
            // buttons that actually appear here. The first has no Back and the last no Skip.
            var obstacles: [CGRect] = []
            if index > 0 { obstacles.append(layout.controls.back) }
            if index < pages.count - 1 { obstacles.append(layout.controls.skip) }
            page.geometry = layout.pageGeometry(navigationObstacles: obstacles)
            page.arrangement = arrangement
            page.margins = margins
        }

        // Make the scrollable area exactly one viewport per page.
        let size = CGSize(width: bounds.width * CGFloat(pages.count), height: bounds.height)
        if contentSize != size {
            contentSize = size
        }
    }

    // MARK: - Page Movement

    /// A 0.5 second critically damped spring with an initial velocity of 1.5 viewport
    /// distances per second reaches about 80% after 0.16 seconds. UIKit reports only the
    /// final offset, so the Continue entrance test checks this against the presentation layer.
    private static let mediaRevealDelay: TimeInterval = 0.16

    /// The current spring's reveal, cancelled when the user redirects or interrupts it.
    private var pendingReveal: Task<Void, Never>?

    /// Moves the pages together so both remain visible and the controls follow the same spring.
    /// Only a completed movement may settle the controller on its destination.
    func move(toPage index: Int, animated: Bool, completion: @escaping () -> Void) {
        cancelPendingReveal()
        guard animated else {
            scroll(toPage: index)
            completion()
            return
        }

        // Starting at the presentation position lets a second tap redirect a moving page.
        UIView.animate(withDuration: 0.5, delay: 0, usingSpringWithDamping: 1, initialSpringVelocity: 1.5,
                       options: [.allowUserInteraction, .beginFromCurrentState]) {
            self.scroll(toPage: index)
        } completion: { finished in
            if finished { completion() }
        }

        let page = pages[index]
        guard page.hasPendingMediaEntrance else { return }
        pendingReveal = Task { [weak page] in
            await WelcomeEntrance.pause(for: Self.mediaRevealDelay)
            guard !Task.isCancelled else { return }
            page?.revealMedia()
        }
    }

    /// Discards the previous spring's deadline even if a later tap targets that same page.
    func cancelPendingReveal() {
        pendingReveal?.cancel()
        pendingReveal = nil
    }

    /// Starts a media entrance at 60% visibility during a drag or 80% on landing.
    func revealMedia(landingOn destination: Int?) {
        // At most one page can fill more than half the viewport. Checking only that page
        // keeps the work per scroll event constant, including during rubber banding.
        let index = destination ?? nearestPage
        let visibleShare = 1 - abs(position - CGFloat(index))
        let threshold: CGFloat = destination == nil ? 0.6 : 0.8
        if visibleShare >= threshold {
            pages[index].revealMedia()
        }
    }

    // MARK: - Scroll View Delegate

    /// Reports the start of a drag.
    func scrollViewWillBeginDragging(_ scrollView: UIScrollView) {
        onSwipeBegan?()
    }

    /// Reports every change in position.
    func scrollViewDidScroll(_ scrollView: UIScrollView) {
        // Use reading order so the exposed edge also follows right-to-left layouts.
        let position = self.position
        let edge: WelcomePageContentView?
        if position < 0 {
            edge = pages.first
        } else if position > CGFloat(pages.count - 1) {
            edge = pages.last
        } else {
            edge = nil
        }
        if edge !== overscrollingPage {
            overscrollingPage?.allowsHorizontalOverflow = false
            overscrollingPage = edge
            edge?.allowsHorizontalOverflow = true
        }
        onScroll?()
    }

    /// Reports where a released swipe will land, while the pages are still decelerating toward it.
    func scrollViewWillEndDragging(_ scrollView: UIScrollView, withVelocity velocity: CGPoint,
                                   targetContentOffset: UnsafeMutablePointer<CGPoint>) {
        onSwipeTargetChanged?(nearestPage(atOffsetX: targetContentOffset.pointee.x))
    }

    /// Reports a swipe that ends without deceleration as settled straight away.
    func scrollViewDidEndDragging(_ scrollView: UIScrollView, willDecelerate decelerate: Bool) {
        if !decelerate {
            onSettle?()
        }
    }

    /// Reports a swipe as settled once its momentum has stopped.
    func scrollViewDidEndDecelerating(_ scrollView: UIScrollView) {
        onSettle?()
    }

    /// Reports a scrolling animation UIKit runs itself, such as VoiceOver's three-finger page scroll.
    func scrollViewDidEndScrollingAnimation(_ scrollView: UIScrollView) {
        onSettle?()
    }
}
