//
//  WelcomeSheetLayout.swift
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

/// Chooses a floating sheet's proportions from its window, independently of view lifecycle.
/// Page measurement and presentation use the same available space and default size.
internal struct WelcomeSheetLayout: Equatable {

    /// The usual minimum sheet size, and the presentation's fallback before pages are measured.
    static let defaultSize = CGSize(width: 540, height: 620)

    /// The closest a floating sheet comes to the window's safe area edges.
    static let screenMargin: CGFloat = 16

    /// Window geometry, independent of the sheet's own changing size.
    struct Space: Equatable {
        let bounds: CGRect
        let safeBounds: CGRect

        /// The space a sheet may fill. Vertically, the larger of the screen margin and each safe area
        /// inset applies to both edges, so a tall sheet ends just above a home indicator, reaches as
        /// far toward the top, and stays centered. Horizontally, it keeps the margin within the safe area.
        var availableBounds: CGRect {
            // A safe area inset already keeps the sheet clear of its edge, so it replaces the margin there.
            let verticalGap = max(WelcomeSheetLayout.screenMargin,
                                  safeBounds.minY - bounds.minY, bounds.maxY - safeBounds.maxY)

            let horizontal = safeBounds.insetBy(dx: WelcomeSheetLayout.screenMargin, dy: 0)
            return CGRect(x: horizontal.minX, y: bounds.minY + verticalGap,
                          width: max(0, horizontal.width), height: max(0, bounds.height - verticalGap * 2))
        }

        /// Centers vertically on the whole window, and horizontally too, shifting sideways only as
        /// far as an uneven safe area requires.
        func frame(for preferredSize: CGSize) -> CGRect {
            // Fall back to the default size before the pages are measured, then fit within the margins.
            let available = availableBounds
            var size = preferredSize
            if size.width <= 0 || size.height <= 0 {
                size = WelcomeSheetLayout.defaultSize
            }
            size.width = min(size.width, available.width)
            size.height = min(size.height, available.height)

            // Center each axis on the window, clamped so the sheet stays within the available area.
            /// Centers one axis without allowing either end to cross the safe bounds.
            func centered(_ length: CGFloat, on center: CGFloat, within minimum: CGFloat, _ maximum: CGFloat) -> CGFloat {
                min(max(center - length / 2, minimum), maximum - length).rounded()
            }
            return CGRect(x: centered(size.width, on: bounds.midX, within: available.minX, available.maxX),
                          y: centered(size.height, on: bounds.midY, within: available.minY, available.maxY),
                          width: size.width, height: size.height)
        }
    }

    /// `nil` before a floating presentation has a window, or while the flow covers the screen.
    var space: Space?
    var hasHostPreferredContentSize = false
    /// Keep the exact text category in the measurement key. Two sizes may share an
    /// arrangement but still wrap to a different number of lines.
    var contentSizeCategory: UIContentSizeCategory = .large
    var isCompact = false
    var safeAreaInsets: UIEdgeInsets = .zero
    var isRightToLeft = false

    /// Larger accessibility fonts always get a full-width column.
    var usesAccessibilityText: Bool { contentSizeCategory.isAccessibilityCategory }

    /// Short screens and wide sheets place media beside the text. Sheet fitting and
    /// the visible pages must agree on this choice or the tallest page can be clipped.
    var pageArrangement: WelcomePageContentView.Arrangement {
        (isCompact || isWide) && !usesAccessibilityText ? .sideBySide : .stacked
    }

    /// Short windows give media and text separate columns. Explicit host sizes keep their layout.
    var isWide: Bool {
        guard !hasHostPreferredContentSize, let space else { return false }
        return space.bounds.height < 800
    }

    /// Narrow portrait windows leave more of the app visible unless larger text needs the space.
    private var usesSmallPortraitSheet: Bool {
        guard !hasHostPreferredContentSize, !isWide, !usesAccessibilityText, let space else { return false }
        // A non-wide window is at least 800 points tall, so this also implies portrait.
        return space.bounds.width < 700
    }

    /// Whether the sheet sets its content and controls further in from its edges. Only a stacked
    /// sheet on a large screen does. Wide, small portrait, and host-sized sheets, and those at
    /// accessibility text sizes, keep the standard spacing so their content keeps its room.
    private var isRoomy: Bool {
        space != nil && !hasHostPreferredContentSize && !isWide && !usesAccessibilityText && !usesSmallPortraitSheet
    }

    /// The margins pages keep inside the sheet. A roomy sheet grows to fit its wider margins.
    var pageMargins: WelcomePageContentView.Margins {
        isRoomy ? .roomySheet : .standard
    }

    /// The spacing the sheet keeps around its controls. A roomy sheet sets them further in from
    /// its edges and further apart, with corners that stay concentric with Back and Skip.
    var controlSpacing: WelcomeControlsLayout.SheetSpacing {
        isRoomy ? .roomy : .standard
    }

    /// The actual width available for measuring wrapped text and custom media.
    func width(forContentWidth contentWidth: CGFloat, horizontalMargin: CGFloat) -> CGFloat {
        // Wide sheets use a fixed width; others fit the content and margins, but no less than the default.
        var width = isWide ? 736 : max(contentWidth + horizontalMargin * 2, Self.defaultSize.width)

        // Small portrait sheets stay at the default width, leaving more of the app visible.
        if usesSmallPortraitSheet {
            width = min(width, Self.defaultSize.width)
        }

        // Never exceed the space the window has available.
        if let space {
            width = min(width, max(0, space.availableBounds.width))
        }
        return width
    }

    /// Applies the minimum height or portrait cap after measuring the pages and controls.
    func size(width: CGFloat, fittingHeight: CGFloat) -> CGSize {
        var height = isWide ? fittingHeight : max(fittingHeight, Self.defaultSize.height)
        if usesSmallPortraitSheet, let space {
            height = min(height, max(0, floor(space.availableBounds.height * 0.8)))
        }
        return CGSize(width: width, height: height)
    }

    // MARK: - Page Measurement

    /// Measures the sheet from the tallest page and the controls the sheet layout keeps around it,
    /// at the actual width the screen can offer. Wide sheets fit their side-by-side pages; small
    /// portrait sheets cap their height and let pages scroll.
    @MainActor
    func measuredSize(pages: [WelcomePageContentView], controls: WelcomeControlsView,
                      maximumContentWidth: CGFloat) -> CGSize {
        // Find the sheet's width from the content width and its margins, within the space available.
        // The pages lay out with these same margins once the sheet takes this size.
        let margins = pageMargins
        let width = width(forContentWidth: max(1, maximumContentWidth), horizontalMargin: margins.horizontal)

        // Measure at the width the presentation will actually grant, so narrowing the sheet
        // accounts for wrapped text. Each page arranges itself exactly as it will lay out.
        let availableContentWidth = max(0, width - margins.horizontal * 2)
        let arrangement = pageArrangement
        let tallestPage = pages.lazy.map {
            $0.fittingHeight(forAvailableWidth: availableContentWidth, arrangement: arrangement)
        }.max() ?? 0

        // Lay the controls out in a sheet of this width, in the same compact bar or rows as on screen,
        // to find the space they leave the pages. Their clearances don't depend on the sheet's height.
        let environment = WelcomeControlsLayout.Environment(
            bounds: CGRect(origin: .zero, size: CGSize(width: width, height: WelcomeSheetLayout.defaultSize.height)),
            safeAreaInsets: safeAreaInsets, isCompact: isCompact,
            isSheet: true, sheetSpacing: controlSpacing, isRightToLeft: isRightToLeft
        )
        let insets = controls.measure(in: environment).contentInsets

        // Fit the tallest page and its padding between the controls, within the sheet's size limits.
        let height = ceil(insets.top + margins.vertical * 2 + tallestPage + insets.bottom)
        return size(width: width, fittingHeight: height)
    }
}
