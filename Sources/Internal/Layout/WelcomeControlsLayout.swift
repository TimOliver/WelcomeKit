//
//  WelcomeControlsLayout.swift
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

/// Measures the fixed controls and the usable page area from the window's current geometry.
/// It has no view state: the controller supplies measurements and applies the returned frames.
@MainActor
internal struct WelcomeControlsLayout {

    // MARK: - Shared Metrics

    /// The inset that keeps a sheet's controls concentric with its rounded corners.
    static let sheetCornerInset: CGFloat = 24

    /// The usual space between the primary button and the sides and bottom of its surface.
    static let footerEdgeMargin: CGFloat = 24

    /// The corner radius of a floating sheet, concentric with its inset navigation buttons.
    static func sheetCornerRadius(buttonHeight: CGFloat) -> CGFloat {
        sheetCornerInset + buttonHeight / 2
    }

    // MARK: - Inputs

    /// A snapshot of the physical space and traits used by every part of one layout pass.
    struct Environment {
        let bounds: CGRect
        let safeAreaInsets: UIEdgeInsets
        let isCompact: Bool
        let isSheet: Bool
        let isRightToLeft: Bool
        let verticalBarStrip: CGRect?
        let occlusions: [CGRect]

        var safeBounds: CGRect { bounds.inset(by: safeAreaInsets) }

        /// A visible system bar needs enough width for a navigation button beside the page.
        var verticalGutter: CGRect? {
            guard !isCompact, let strip = verticalBarStrip, strip.width >= 44 else { return nil }
            return strip
        }

        /// Captures UIKit's geometry once, including camera and corner reservations when available.
        @MainActor
        init(view: UIView, traits: UITraitCollection, isSheet: Bool) {
            let bounds = view.bounds
            let safeBounds = bounds.inset(by: view.safeAreaInsets)
            let isRightToLeft = view.effectiveUserInterfaceLayoutDirection == .rightToLeft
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
            self.init(bounds: bounds, safeAreaInsets: view.safeAreaInsets,
                      isCompact: traits.verticalSizeClass == .compact,
                      isSheet: isSheet, isRightToLeft: isRightToLeft,
                      verticalBarStrip: strip, occlusions: occlusions)
        }

        /// Also accepts supplied geometry, so unusual screen shapes can be verified independently.
        init(bounds: CGRect, safeAreaInsets: UIEdgeInsets, isCompact: Bool, isSheet: Bool,
             isRightToLeft: Bool, verticalBarStrip: CGRect? = nil, occlusions: [CGRect] = []) {
            self.bounds = bounds
            self.safeAreaInsets = safeAreaInsets
            self.isCompact = isCompact
            self.isSheet = isSheet
            self.isRightToLeft = isRightToLeft
            self.verticalBarStrip = verticalBarStrip
            self.occlusions = occlusions
        }
    }

    /// Navigation sizes are fixed for a pass; the primary title and page indicator depend on width.
    struct Measurements {
        let back: CGSize
        let skip: CGSize
        let progressSize: (CGFloat) -> CGSize
        let primaryHeight: (CGFloat) -> CGFloat
        let progressDotInset: CGFloat

        /// Measures the controller's live controls. Navigation buttons keep a 44-point touch target.
        @MainActor
        init(back: UIButton, skip: UIButton, primary: UIButton, pageControl: UIPageControl) {
            func navigationSize(_ button: UIButton) -> CGSize {
                let size = button.sizeThatFits(CGSize(width: CGFloat.greatestFiniteMagnitude, height: 44))
                return CGSize(width: max(44, ceil(size.width)), height: max(44, ceil(size.height)))
            }
            self.back = navigationSize(back)
            self.skip = navigationSize(skip)
            progressSize = { width in
                pageControl.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
            }
            primaryHeight = { width in
                ceil(primary.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude)).height)
            }
            // The system indicator centers an 8-point dot within its one-page width.
            progressDotInset = (pageControl.size(forNumberOfPages: 1).width - 8) / 2
        }

        /// Accepts fixed sizes, so geometry can be verified without live controls.
        init(back: CGSize, skip: CGSize, progressSize: @escaping (CGFloat) -> CGSize,
             primaryHeight: @escaping (CGFloat) -> CGFloat, progressDotInset: CGFloat) {
            self.back = back
            self.skip = skip
            self.progressSize = progressSize
            self.primaryHeight = primaryHeight
            self.progressDotInset = progressDotInset
        }
    }

    let environment: Environment
    let maximumContentWidth: CGFloat
    let measurements: Measurements

    // MARK: - Result

    /// Control frames are all in the controller's coordinate space, before footer conversion.
    struct ControlFrames {
        var back: CGRect
        var skip: CGRect
        var progress: CGRect
        var primary: CGRect
        var contentTop: CGFloat

        /// The indicator's resting frame without Back, when it slides into Back's place.
        var progressWithoutBack: CGRect? = nil
    }

    /// Everything the controller needs to apply this layout to its controls and pages.
    struct Result {
        let controls: ControlFrames
        let background: CGRect
        let contentInsets: UIEdgeInsets

        /// The safe area's top edge, which an overflowing page may rise to while clearing the
        /// visible navigation buttons, or `nil` when every control shares one compact bar.
        let navigationRowTop: CGFloat?
        let isAtTop: Bool
        let hasVerticalGutter: Bool

        var footerTop: CGFloat? { isAtTop ? nil : background.minY }
        var headerBottom: CGFloat? { isAtTop ? background.maxY : nil }
    }

    // MARK: - Layout

    /// Resolves standard rows, a side gutter, or a compact row beside a camera from the same snapshot.
    func makeLayout() -> Result {
        let safeBounds = environment.safeBounds
        let gutter = environment.verticalGutter
        let placement = gutter.map { gutterPlacement(in: $0) }
        let layoutBounds = placement.map { contentBounds(in: safeBounds, besideGutterColumnAt: $0.centerX) }
            ?? safeBounds
        let hiddenBarStrip = environment.isCompact ? environment.verticalBarStrip : nil
        let occlusions = hiddenBarStrip == nil ? [] : environment.occlusions
        let camera = occlusions.min(by: { $0.width < $1.width })
        let isAtTop = camera.map { $0.midY < environment.bounds.midY } ?? false

        // A hidden system bar leaves room beside the camera instead of a full-height side inset.
        var barBounds = layoutBounds
        if let camera, let hiddenBarStrip {
            if hiddenBarStrip.minX >= layoutBounds.maxX {
                barBounds.size.width = max(0, camera.minX - barBounds.minX)
            } else {
                barBounds.size.width = max(0, barBounds.maxX - camera.maxX)
                barBounds.origin.x = camera.maxX
            }
        }
        var frames = environment.isCompact
            ? compactFrames(in: barBounds, beside: camera, atTop: isAtTop)
            : standardFrames(in: layoutBounds, hasVerticalGutter: placement != nil)
        if let placement {
            let gutterFrames = navigationButtonFrames(at: placement, besidePrimary: frames.primary)
            frames.back = gutterFrames.back
            frames.skip = gutterFrames.skip
            frames.contentTop = safeBounds.minY + 8
        }

        // The background reaches the nearest screen edge and includes the camera's reserved
        // corner. Once that corner is above or below the page, it needs no extra side margin.
        var footerTop = environment.isCompact
            ? min(frames.back.minY, frames.skip.minY, frames.progress.minY, frames.primary.minY) - 8
            : min(frames.progress.minY, frames.primary.minY) - 4
        let background: CGRect
        if isAtTop {
            let barBottom = max(frames.back.maxY, frames.skip.maxY, frames.progress.maxY, frames.primary.maxY) + 8
            let occlusionBottom = occlusions.filter { $0.minY < barBottom }.map(\.maxY).max() ?? 0
            background = CGRect(x: 0, y: 0, width: environment.bounds.width,
                                height: max(barBottom, occlusionBottom))
        } else {
            if environment.isCompact {
                let occlusionTop = occlusions.filter { $0.maxY > footerTop }.map(\.minY).min() ?? footerTop
                footerTop = min(footerTop, occlusionTop)
            }
            background = CGRect(x: 0, y: footerTop, width: environment.bounds.width,
                                height: max(0, environment.bounds.maxY - footerTop))
        }
        let contentTop = isAtTop ? background.maxY + 4 : frames.contentTop
        let contentBottom = isAtTop ? safeBounds.maxY - 8 : footerTop - 4
        var pageBounds = layoutBounds
        if let hiddenBarStrip {
            let usableStrip = CGRect(x: hiddenBarStrip.minX, y: contentTop,
                                     width: hiddenBarStrip.width, height: max(0, contentBottom - contentTop))
            if occlusions.allSatisfy({ !$0.intersects(usableStrip) }) {
                pageBounds = pageBounds.union(hiddenBarStrip)
            }
        }
        let insets = UIEdgeInsets(top: contentTop, left: pageBounds.minX,
                                 bottom: max(0, environment.bounds.maxY - contentBottom),
                                 right: max(0, environment.bounds.maxX - pageBounds.maxX))
        return Result(controls: frames, background: background, contentInsets: insets,
                      navigationRowTop: environment.isCompact ? nil : safeBounds.minY,
                      isAtTop: isAtTop, hasVerticalGutter: placement != nil)
    }

    /// Places Back and Skip above the page, with the indicator and a full-width primary button below.
    private func standardFrames(in safeBounds: CGRect, hasVerticalGutter: Bool) -> ControlFrames {
        let controlWidth = min(max(200, maximumContentWidth), max(0, safeBounds.width - Self.footerEdgeMargin * 2))
        let controlX = safeBounds.midX - controlWidth / 2
        let backSize = measurements.back
        let skipSize = measurements.skip
        let rowHeight = max(44, backSize.height, skipSize.height)
        let sideInset: CGFloat = environment.isSheet ? Self.sheetCornerInset : 16
        let rowTop = safeBounds.minY + (environment.isSheet ? Self.sheetCornerInset : 0)
        let leadingX = safeBounds.minX + sideInset
        let trailingX = safeBounds.maxX - sideInset
        let back = CGRect(x: environment.isRightToLeft ? trailingX - backSize.width : leadingX,
                          y: rowTop + (rowHeight - backSize.height) / 2,
                          width: backSize.width, height: backSize.height)
        let skip = CGRect(x: environment.isRightToLeft ? leadingX : trailingX - skipSize.width,
                          y: rowTop + (rowHeight - skipSize.height) / 2,
                          width: skipSize.width, height: skipSize.height)

        // A home indicator adds the usual margin above itself; a sheet or gutter uses its own edge.
        let bottomMargin: CGFloat
        if environment.isSheet || hasVerticalGutter {
            bottomMargin = Self.footerEdgeMargin
        } else if environment.safeAreaInsets.bottom > 0 {
            bottomMargin = environment.safeAreaInsets.bottom + Self.footerEdgeMargin
        } else {
            bottomMargin = 16
        }
        let primaryHeight = measurements.primaryHeight(controlWidth)
        let progressHeight = ceil(measurements.progressSize(controlWidth).height)
        let primary = CGRect(x: controlX, y: environment.bounds.maxY - bottomMargin - primaryHeight,
                             width: controlWidth, height: primaryHeight)
        let progress = CGRect(x: controlX, y: primary.minY - 4 - progressHeight,
                              width: controlWidth, height: progressHeight)
        return ControlFrames(back: back, skip: skip, progress: progress, primary: primary,
                             contentTop: rowTop + rowHeight + 8)
    }

    /// Places every control in one row, following either edge when a camera determines its position.
    private func compactFrames(in safeBounds: CGRect, beside camera: CGRect?, atTop: Bool) -> ControlFrames {
        // Screen edges share the page's margin; a camera needs only a 16-point gap. Resolve its
        // physical side before mirroring the controls for a right-to-left interface.
        let cameraIsLeading = camera.map {
            environment.isRightToLeft ? $0.midX > safeBounds.midX : $0.midX < safeBounds.midX
        }
        let leadingInset: CGFloat = cameraIsLeading == true ? 16 : WelcomePageContentView.horizontalMargin
        let trailingInset: CGFloat = cameraIsLeading == false ? 16 : WelcomePageContentView.horizontalMargin
        let leadingX = safeBounds.minX + leadingInset
        let trailingX = safeBounds.maxX - trailingInset
        let backSize = measurements.back
        let skipSize = measurements.skip
        let progressSize = measurements.progressSize(safeBounds.width)
        let dotInset = measurements.progressDotInset
        let progressMaxX = leadingX + backSize.width + 16 - dotInset + ceil(progressSize.width)
        let roomForPrimary = trailingX - progressMaxX - 16 - skipSize.width - 12
        let preferredWidth = max(0, floor(safeBounds.width / 3))
        let primaryWidth = min(preferredWidth, max(roomForPrimary, 120))
        let rowHeight = max(measurements.primaryHeight(primaryWidth), backSize.height, skipSize.height)
        let primarySize = CGSize(width: primaryWidth, height: rowHeight)
        let preferredMidY = camera?.midY ?? (atTop
            ? safeBounds.minY + 8 + rowHeight / 2
            : safeBounds.maxY - 8 - rowHeight / 2)
        let rowMidY = max(8 + rowHeight / 2,
                         min(preferredMidY, environment.bounds.maxY - 8 - rowHeight / 2))

        func frame(_ size: CGSize, leadingEdge x: CGFloat) -> CGRect {
            CGRect(x: x, y: rowMidY - size.height / 2, width: size.width, height: size.height)
        }
        var back = frame(backSize, leadingEdge: leadingX)
        var primary = frame(primarySize, leadingEdge: trailingX - primarySize.width)
        var skip = frame(skipSize, leadingEdge: primary.minX - 12 - skipSize.width)
        var progress = frame(CGSize(width: ceil(progressSize.width), height: ceil(progressSize.height)),
                             leadingEdge: back.maxX + 16 - dotInset)
        var progressWithoutBack = progress
        progressWithoutBack.origin.x = leadingX - dotInset
        if environment.isRightToLeft {
            let mirror = { (rect: CGRect) in
                CGRect(x: safeBounds.minX + safeBounds.maxX - rect.maxX, y: rect.minY,
                       width: rect.width, height: rect.height)
            }
            back = mirror(back)
            primary = mirror(primary)
            skip = mirror(skip)
            progress = mirror(progress)
            progressWithoutBack = mirror(progressWithoutBack)
        }
        return ControlFrames(back: back, skip: skip, progress: progress, primary: primary,
                             contentTop: safeBounds.minY + 8, progressWithoutBack: progressWithoutBack)
    }

    // MARK: - Vertical Gutter

    /// Centers Skip below the system bar and Back beside the primary button in the same column.
    private func navigationButtonFrames(at placement: (top: CGFloat, centerX: CGFloat),
                                        besidePrimary primary: CGRect) -> (back: CGRect, skip: CGRect) {
        let backSize = measurements.back
        let skipSize = measurements.skip
        let back = CGRect(x: placement.centerX - backSize.width / 2, y: primary.midY - backSize.height / 2,
                          width: backSize.width, height: backSize.height)
        let skipY = min(placement.top, back.minY - 12 - skipSize.height)
        let skip = CGRect(x: placement.centerX - skipSize.width / 2, y: skipY,
                          width: skipSize.width, height: skipSize.height)
        return (back, skip)
    }

    /// Moves the usable content edge to the button column, avoiding a second margin beside the gutter.
    private func contentBounds(in safeBounds: CGRect, besideGutterColumnAt centerX: CGFloat) -> CGRect {
        let columnWidth = max(measurements.back.width, measurements.skip.width)
        var bounds = safeBounds
        if centerX > safeBounds.midX {
            bounds.size.width = max(0, centerX - columnWidth / 2 - safeBounds.minX)
        } else {
            let minX = centerX + columnWidth / 2
            bounds.size.width = max(0, safeBounds.maxX - minX)
            bounds.origin.x = minX
        }
        return bounds
    }

    /// Finds the first usable point below the system's content and the camera's column center.
    private func gutterPlacement(in gutter: CGRect) -> (top: CGFloat, centerX: CGFloat) {
        let regions = environment.occlusions.filter { $0.midY < gutter.midY }
        let top = regions.map(\.maxY).reduce(gutter.minY, max)
        let centerX = regions.min(by: { $0.width < $1.width })?.midX ?? gutter.midX
        return (top + 8, centerX)
    }
}
