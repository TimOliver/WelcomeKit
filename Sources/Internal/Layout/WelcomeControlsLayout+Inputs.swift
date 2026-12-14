//
//  WelcomeControlsLayout+Inputs.swift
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

/// Captures UIKit's geometry and control sizes before calculating any frames. Tests
/// can supply the same inputs directly for window shapes the simulator cannot reproduce.
extension WelcomeControlsLayout {

    /// A snapshot of the physical space and traits used by every part of one layout pass.
    struct Environment {
        let bounds: CGRect
        let safeAreaInsets: UIEdgeInsets
        let isCompact: Bool
        let isSheet: Bool

        /// The spacing a sheet keeps around its controls. Ignored outside a sheet.
        let sheetSpacing: SheetSpacing
        let isRightToLeft: Bool
        let verticalBarStrip: CGRect?
        let occlusions: [CGRect]

        /// The span available to Back and Skip after margins and window controls.
        let navigationBounds: CGRect

        var safeBounds: CGRect { bounds.inset(by: safeAreaInsets) }

        /// A visible system bar needs enough width for a navigation button beside the page.
        var verticalGutter: CGRect? {
            guard !isCompact, let strip = verticalBarStrip, strip.width >= 44 else { return nil }
            return strip
        }

        /// Captures UIKit's geometry once, including camera and corner reservations when available.
        @MainActor
        init(view: UIView, traits: UITraitCollection, isSheet: Bool, sheetSpacing: SheetSpacing = .standard) {
            // Read the view's current geometry once for the whole pass.
            let bounds = view.bounds
            let safeBounds = bounds.inset(by: view.safeAreaInsets)
            let isRightToLeft = view.effectiveUserInterfaceLayoutDirection == .rightToLeft

            // Find the strip of safe area the system's vertical bar occupies, and the cutouts within it.
            var strip: CGRect?
            var occlusions: [CGRect] = []
            #if compiler(>=6.4)
            if #available(iOS 27.1, *) {
                // The trait uses reading order, while the safe area uses physical edges.
                let isOnLeft: Bool?
                switch traits.verticalBarEdge {
                case .leading: isOnLeft = !isRightToLeft
                case .trailing: isOnLeft = isRightToLeft
                default: isOnLeft = nil
                }

                // The strip runs from the screen edge to the safe area, the full safe height.
                if let isOnLeft {
                    let candidate = isOnLeft
                        ? CGRect(x: bounds.minX, y: safeBounds.minY,
                                 width: safeBounds.minX - bounds.minX, height: safeBounds.height)
                        : CGRect(x: safeBounds.maxX, y: safeBounds.minY,
                                 width: bounds.maxX - safeBounds.maxX, height: safeBounds.height)
                    if candidate.width > 0 {
                        strip = candidate
                        occlusions = view.reservedRegions(kind: .occlusion).map(\.frame)
                            .filter { $0.intersects(candidate) }
                    }
                }
            }
            #endif

            // A phone's rounded corners can widen the horizontal safe area too. Only
            // reserve extra space for window controls on platforms that have them.
            var windowControlsInsets: UIEdgeInsets?
            if #available(iOS 26.0, *), !isSheet, traits.userInterfaceIdiom != .phone {
                windowControlsInsets = view.edgeInsets(for: .safeArea(cornerAdaptation: .horizontal))
            }

            self.init(bounds: bounds, safeAreaInsets: view.safeAreaInsets,
                      isCompact: traits.verticalSizeClass == .compact,
                      isSheet: isSheet, sheetSpacing: sheetSpacing, isRightToLeft: isRightToLeft,
                      verticalBarStrip: strip, occlusions: occlusions,
                      layoutMargins: view.layoutMargins, windowControlsInsets: windowControlsInsets)
        }

        /// Also accepts supplied geometry, so unusual screen shapes can be verified independently.
        init(bounds: CGRect, safeAreaInsets: UIEdgeInsets, isCompact: Bool, isSheet: Bool,
             sheetSpacing: SheetSpacing = .standard, isRightToLeft: Bool, verticalBarStrip: CGRect? = nil, occlusions: [CGRect] = [],
             layoutMargins: UIEdgeInsets = .zero, windowControlsInsets: UIEdgeInsets? = nil) {
            self.bounds = bounds
            self.safeAreaInsets = safeAreaInsets
            self.isCompact = isCompact
            self.isSheet = isSheet
            self.sheetSpacing = sheetSpacing
            self.isRightToLeft = isRightToLeft
            self.verticalBarStrip = verticalBarStrip
            self.occlusions = occlusions

            // Follow UIKit's navigation margins on full-screen presentations. Sheets keep
            // their buttons concentric with the corners, independent of the host's margins.
            let safe = bounds.inset(by: safeAreaInsets)
            if isSheet {
                navigationBounds = safe.insetBy(dx: sheetSpacing.cornerInset, dy: 0)
            } else {
                var left = max(safe.minX + 16, bounds.minX + layoutMargins.left)
                var right = min(safe.maxX - 16, bounds.maxX - layoutMargins.right)
                if let windowControlsInsets {
                    let clear = bounds.inset(by: windowControlsInsets)
                    if clear.minX > safe.minX { left = max(left, clear.minX + 24) }
                    if clear.maxX < safe.maxX { right = min(right, clear.maxX - 24) }
                }
                navigationBounds = CGRect(x: left, y: safe.minY, width: right - left, height: safe.height)
            }
        }
    }

    /// Navigation sizes are fixed for a pass; the primary title and page indicator depend on width.
    struct Measurements {
        let back: CGSize
        let skip: CGSize
        let progressSize: (CGFloat) -> CGSize
        let primaryHeight: (CGFloat) -> CGFloat
        let progressDotInset: CGFloat

        /// The primary button's width with its title on a single line, so the compact row can
        /// widen it rather than wrap its title at large text sizes. Zero leaves the compact row's
        /// primary button at its usual share of the row.
        let primaryWidth: CGFloat
    }
}

// MARK: - Measuring Live Controls

// Declared in an extension so the struct keeps its memberwise initializer, which tests use to
// supply fixed sizes.
extension WelcomeControlsLayout.Measurements {

    /// Measures the overlay's live controls. Navigation buttons keep a 44-point touch target.
    @MainActor
    init(back: UIButton, skip: UIButton, primary: UIButton, pageControl: UIPageControl, isCompact: Bool) {
        /// Pads a navigation button's natural size to the minimum touch target.
        func navigationSize(_ button: UIButton) -> CGSize {
            let size = button.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: 44))
            return CGSize(width: max(44, ceil(size.width)), height: max(44, ceil(size.height)))
        }
        self.back = navigationSize(back)
        self.skip = navigationSize(skip)

        // Defer the width-dependent measurements until the layout knows each control's width.
        progressSize = { width in
            pageControl.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        }
        primaryHeight = { width in
            ceil(primary.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
        }

        // Only the compact bar needs the natural title width and the first dot's inset.
        // Stacked controls already fill their column, including when measuring a sheet.
        guard isCompact else {
            primaryWidth = 0
            progressDotInset = 0
            return
        }

        // Measure the primary title unconstrained, so it stays on one line.
        let unconstrained = CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        primaryWidth = ceil(primary.sizeThatFits(unconstrained).width)

        // The system indicator centers an 8-point dot within its one-page width.
        progressDotInset = (pageControl.size(forNumberOfPages: 1).width - 8) / 2
    }
}
