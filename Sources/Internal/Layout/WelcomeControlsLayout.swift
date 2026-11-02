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
/// It has no view state: the controls overlay supplies measurements and applies the returned frames.
@MainActor
internal struct WelcomeControlsLayout {

    // MARK: - Shared Metrics

    /// The inset that keeps a sheet's controls concentric with its rounded corners.
    nonisolated static let sheetCornerInset: CGFloat = 24

    /// The usual space between the primary button and the sides and bottom of its surface.
    nonisolated static let footerEdgeMargin: CGFloat = 24

    /// The usual space between the page indicator and the primary button below it.
    nonisolated static let indicatorGap: CGFloat = 4

    /// The spacing a floating sheet keeps around its controls.
    struct SheetSpacing: Equatable {

        /// How far Back and Skip sit from the sheet's top and sides, concentric with its corners.
        var cornerInset: CGFloat

        /// How far the primary button sits above the sheet's bottom edge.
        var bottomInset: CGFloat

        /// The space between the page indicator and the primary button below it.
        var indicatorGap: CGFloat

        /// The spacing for most sheets, which keeps the controls close to the edges to leave room for content.
        static let standard = SheetSpacing(cornerInset: WelcomeControlsLayout.sheetCornerInset,
                                           bottomInset: WelcomeControlsLayout.footerEdgeMargin,
                                           indicatorGap: WelcomeControlsLayout.indicatorGap)

        /// The spacing for a stacked sheet on a large screen, which can afford to set its controls
        /// further in from its edges and space them further apart. The sheet's corners grow with
        /// the corner inset, staying concentric with Back and Skip.
        static let roomy = SheetSpacing(cornerInset: 32, bottomInset: 40, indicatorGap: 12)
    }

    /// The corner radius of a floating sheet, concentric with its inset navigation buttons.
    /// - Parameters:
    ///   - buttonHeight: The height of the navigation buttons in the sheet's corners.
    ///   - inset: How far the sheet insets those buttons from its edges.
    static func sheetCornerRadius(buttonHeight: CGFloat, inset: CGFloat = sheetCornerInset) -> CGFloat {
        inset + buttonHeight / 2
    }

    // MARK: - Inputs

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

        /// The safe area widened at its top corners to clear the window's controls, such as the
        /// traffic lights of a windowed iPad app. The top row's buttons stay within it.
        let windowControlsInsets: UIEdgeInsets

        var safeBounds: CGRect { bounds.inset(by: safeAreaInsets) }

        /// The span of the top row that's clear of the window's controls.
        var windowControlsBounds: CGRect { bounds.inset(by: windowControlsInsets) }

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

            // A windowed app's controls sit in a top corner. Adapting the safe area horizontally
            // keeps the top row at its usual height while moving its edges in beside them. A
            // floating sheet sits clear of the window's corners, so only a full-screen flow needs this.
            var windowControlsInsets = view.safeAreaInsets
            if #available(iOS 26.0, *), !isSheet {
                windowControlsInsets = view.edgeInsets(for: .safeArea(cornerAdaptation: .horizontal))
            }

            self.init(bounds: bounds, safeAreaInsets: view.safeAreaInsets,
                      isCompact: traits.verticalSizeClass == .compact,
                      isSheet: isSheet, sheetSpacing: sheetSpacing, isRightToLeft: isRightToLeft,
                      verticalBarStrip: strip, occlusions: occlusions,
                      windowControlsInsets: windowControlsInsets)
        }

        /// Also accepts supplied geometry, so unusual screen shapes can be verified independently.
        /// Without `windowControlsInsets`, the top row only keeps within the safe area.
        init(bounds: CGRect, safeAreaInsets: UIEdgeInsets, isCompact: Bool, isSheet: Bool,
             sheetSpacing: SheetSpacing = .standard, isRightToLeft: Bool, verticalBarStrip: CGRect? = nil, occlusions: [CGRect] = [],
             windowControlsInsets: UIEdgeInsets? = nil) {
            self.bounds = bounds
            self.safeAreaInsets = safeAreaInsets
            self.isCompact = isCompact
            self.isSheet = isSheet
            self.sheetSpacing = sheetSpacing
            self.isRightToLeft = isRightToLeft
            self.verticalBarStrip = verticalBarStrip
            self.occlusions = occlusions
            self.windowControlsInsets = windowControlsInsets ?? safeAreaInsets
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
        /// widen it rather than wrap its title at large text sizes.
        let primaryWidth: CGFloat

        /// Measures the overlay's live controls. Navigation buttons keep a 44-point touch target.
        @MainActor
        init(back: UIButton, skip: UIButton, primary: UIButton, pageControl: UIPageControl) {
            // Measure Back and Skip at their natural size, padded out to the minimum touch target.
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

            // Measure the primary title unconstrained, so it stays on one line.
            let unconstrained = CGSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
            primaryWidth = ceil(primary.sizeThatFits(unconstrained).width)

            // The system indicator centers an 8-point dot within its one-page width.
            progressDotInset = (pageControl.size(forNumberOfPages: 1).width - 8) / 2
        }

        /// Accepts fixed sizes, so geometry can be verified without live controls.
        /// A zero `primaryWidth` leaves the compact row's primary button at its usual share of the row.
        init(back: CGSize, skip: CGSize, progressSize: @escaping (CGFloat) -> CGSize,
             primaryHeight: @escaping (CGFloat) -> CGFloat, progressDotInset: CGFloat,
             primaryWidth: CGFloat = 0) {
            self.back = back
            self.skip = skip
            self.progressSize = progressSize
            self.primaryHeight = primaryHeight
            self.progressDotInset = progressDotInset
            self.primaryWidth = primaryWidth
        }
    }

    let environment: Environment
    let maximumContentWidth: CGFloat
    let measurements: Measurements

    /// The space between a compact row and the screen edge, which its background also leaves on the
    /// row's other side so the controls sit centered in it. A floating sheet needs a little more room.
    private var compactRowGap: CGFloat {
        environment.isSheet ? 16 : 8
    }

    /// How far a sheet with a compact bar moves its page area down, away from the rounded top. The
    /// area keeps its height, ending a little into the empty space above the row instead.
    private var compactSheetContentShift: CGFloat {
        environment.isSheet ? 8 : 0
    }

    // MARK: - Result

    /// Control frames are all in the overlay's coordinate space, shared with the controller.
    struct ControlFrames {
        var back: CGRect
        var skip: CGRect
        var progress: CGRect
        var primary: CGRect
        var contentTop: CGFloat

        /// The indicator's resting frame without Back, when it slides into Back's place.
        var progressWithoutBack: CGRect? = nil
    }

    /// The overlay's control geometry and the surrounding space available for the controller's pages.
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

        /// The first footer control's edge. Content can use the background's empty top margin
        /// before it needs to scroll, while the background itself still follows `footerTop`.
        var footerContentBottom: CGFloat? {
            isAtTop ? nil : min(controls.progress.minY, controls.primary.minY)
        }

        /// The space one page lays out in, clear of these controls.
        /// - Parameter navigationObstacles: The frames of Back and Skip where each is visible on the
        ///   page. A side gutter keeps them beside the page, so there they're ignored.
        /// - Returns: The page's insets, the bar edges it measures overlap against, and the
        ///   navigation row it may rise into when it would otherwise scroll.
        func pageGeometry(navigationObstacles: [CGRect]) -> WelcomePageContentView.Geometry {
            // A page may rise to the top of the buttons it must clear. Without any, it keeps a
            // minimum gap below the safe area, which a side gutter can make a little smaller.
            let navigationRow = navigationRowTop.map { safeTop in
                let obstacles = hasVerticalGutter ? [] : navigationObstacles
                let top = obstacles.map(\.minY).min() ?? safeTop + (hasVerticalGutter ? 20 : 24)
                return WelcomePageContentView.NavigationRow(top: top, obstacles: obstacles)
            }
            return WelcomePageContentView.Geometry(contentInsets: contentInsets, headerBottom: headerBottom,
                                                   footerTop: footerTop, footerContentBottom: footerContentBottom,
                                                   navigationRow: navigationRow)
        }
    }

    // MARK: - Layout

    /// Resolves one of three layouts from the same snapshot: one compact row, a side gutter beside
    /// the page, or the standard rows above and below it.
    func makeLayout() -> Result {
        if environment.isCompact {
            return compactLayout()
        }
        if let gutter = environment.verticalGutter {
            return gutterLayout(in: gutter)
        }
        return standardLayout()
    }

    /// Back and Skip in a row above the page, with the indicator and primary button below it.
    private func standardLayout() -> Result {
        let safeBounds = environment.safeBounds
        let frames = standardFrames(in: safeBounds, hasVerticalGutter: false)
        return rowsLayout(frames: frames, pageBounds: safeBounds, hasVerticalGutter: false)
    }

    /// Back and Skip in a column beside the page, in the system bar's gutter, with the indicator
    /// and primary button below the page as usual.
    private func gutterLayout(in gutter: CGRect) -> Result {
        let safeBounds = environment.safeBounds

        // Find the gutter's button column and pull the page's edge in to meet it.
        let placement = gutterPlacement(in: gutter)
        let pageBounds = contentBounds(in: safeBounds, besideGutterColumnAt: placement.centerX)

        // The gutter takes Back and Skip out of the top row, so the page can start near the top.
        var frames = standardFrames(in: pageBounds, hasVerticalGutter: true)
        (frames.back, frames.skip) = navigationButtonFrames(at: placement, besidePrimary: frames.primary)
        frames.contentTop = safeBounds.minY + 8

        return rowsLayout(frames: frames, pageBounds: pageBounds, hasVerticalGutter: true)
    }

    /// Finishes the standard and gutter layouts, which share a footer below the page.
    private func rowsLayout(frames: ControlFrames, pageBounds: CGRect, hasVerticalGutter: Bool) -> Result {
        // The footer's background starts a little above its highest control, and the page ends a
        // little above that.
        let footerTop = min(frames.progress.minY, frames.primary.minY) - 4
        return Result(controls: frames, background: footerBackground(from: footerTop),
                      contentInsets: contentInsets(top: frames.contentTop, bottom: footerTop - 4, pageBounds: pageBounds),
                      navigationRowTop: environment.safeBounds.minY, isAtTop: false,
                      hasVerticalGutter: hasVerticalGutter)
    }

    /// Every control in one row, at the top or bottom of the screen. The system bar is hidden, so
    /// its camera decides which edge the row follows, and the bar's strip can join the page.
    private func compactLayout() -> Result {
        let safeBounds = environment.safeBounds

        // A hidden bar's camera is the narrowest of its cutouts, and the row follows its edge.
        let hiddenBarStrip = environment.verticalBarStrip
        let occlusions = hiddenBarStrip == nil ? [] : environment.occlusions
        let camera = occlusions.min(by: { $0.width < $1.width })
        let isAtTop = camera.map { $0.midY < environment.bounds.midY } ?? false

        // A hidden system bar leaves room beside the camera instead of a full-height side inset.
        var barBounds = safeBounds
        if let camera, let hiddenBarStrip {
            if hiddenBarStrip.minX >= safeBounds.maxX {
                barBounds.size.width = max(0, camera.minX - barBounds.minX)
            } else {
                barBounds.size.width = max(0, barBounds.maxX - camera.maxX)
                barBounds.origin.x = camera.maxX
            }
        }
        let frames = compactFrames(in: barBounds, beside: camera)

        // The background leaves a full row gap beyond the row, so the row sits centered between the
        // background's edge and the screen's. It reaches the nearest screen edge and includes the
        // camera's reserved corner. Once that corner is above or below the page, it needs no extra
        // side margin. The page sits between the bar and the opposite safe edge, with a small gap from each.
        let background: CGRect
        let contentTop: CGFloat
        let contentBottom: CGFloat
        if isAtTop {
            let barBottom = max(frames.back.maxY, frames.skip.maxY, frames.progress.maxY, frames.primary.maxY) + compactRowGap
            let occlusionBottom = occlusions.filter { $0.minY < barBottom }.map(\.maxY).max() ?? 0
            background = CGRect(x: 0, y: 0, width: environment.bounds.width,
                                height: max(barBottom, occlusionBottom))
            contentTop = background.maxY + 4
            contentBottom = safeBounds.maxY - 8
        } else {
            let rowTop = min(frames.back.minY, frames.skip.minY, frames.progress.minY, frames.primary.minY) - compactRowGap
            let occlusionTop = occlusions.filter { $0.maxY > rowTop }.map(\.minY).min() ?? rowTop
            let footerTop = min(rowTop, occlusionTop)
            background = footerBackground(from: footerTop)
            contentTop = frames.contentTop
            contentBottom = footerTop - 4 + compactSheetContentShift
        }

        // A hidden bar's strip joins the page if no camera intrudes into the page's height there.
        var pageBounds = safeBounds
        if let hiddenBarStrip {
            let usableStrip = CGRect(x: hiddenBarStrip.minX, y: contentTop,
                                     width: hiddenBarStrip.width, height: max(0, contentBottom - contentTop))
            if occlusions.allSatisfy({ !$0.intersects(usableStrip) }) {
                pageBounds = pageBounds.union(hiddenBarStrip)
            }
        }

        return Result(controls: frames, background: background,
                      contentInsets: contentInsets(top: contentTop, bottom: contentBottom, pageBounds: pageBounds),
                      navigationRowTop: nil, isAtTop: isAtTop, hasVerticalGutter: false)
    }

    /// A footer's background, from its top edge to the bottom of the screen, edge to edge.
    private func footerBackground(from top: CGFloat) -> CGRect {
        CGRect(x: 0, y: top, width: environment.bounds.width, height: max(0, environment.bounds.maxY - top))
    }

    /// Expresses the usable page area as insets from each edge of the view.
    private func contentInsets(top: CGFloat, bottom: CGFloat, pageBounds: CGRect) -> UIEdgeInsets {
        UIEdgeInsets(top: top, left: pageBounds.minX,
                     bottom: max(0, environment.bounds.maxY - bottom),
                     right: max(0, environment.bounds.maxX - pageBounds.maxX))
    }

    /// Places Back and Skip above the page, with the indicator and a full-width primary button below.
    private func standardFrames(in safeBounds: CGRect, hasVerticalGutter: Bool) -> ControlFrames {
        // The footer's controls share the content's width, centered, with a margin on each side.
        let controlWidth = min(max(200, maximumContentWidth), max(0, safeBounds.width - Self.footerEdgeMargin * 2))
        let controlX = safeBounds.midX - controlWidth / 2

        // The top row is tall enough for both buttons, and moves inside a sheet's rounded corners.
        let backSize = measurements.back
        let skipSize = measurements.skip
        let rowHeight = max(44, backSize.height, skipSize.height)
        let sideInset: CGFloat = environment.isSheet ? environment.sheetSpacing.cornerInset : 16
        let rowTop = safeBounds.minY + (environment.isSheet ? environment.sheetSpacing.cornerInset : 0)
        let leadingX = safeBounds.minX + sideInset
        let trailingX = safeBounds.maxX - sideInset

        // Moves a button in beside the window's controls when they share its corner. The
        // controls keep their physical corner, so this applies after mirroring for right-to-left.
        // Only a side the controls occupy gains the gap, so the other keeps its usual margin.
        let clearBounds = environment.windowControlsBounds
        let screenSafeBounds = environment.safeBounds
        let windowControlsGap: CGFloat = 24
        let clearMinX = clearBounds.minX > screenSafeBounds.minX ? clearBounds.minX + windowControlsGap : -CGFloat.infinity
        let clearMaxX = clearBounds.maxX < screenSafeBounds.maxX ? clearBounds.maxX - windowControlsGap : CGFloat.infinity
        func clearingWindowControls(_ frame: CGRect) -> CGRect {
            var frame = frame
            frame.origin.x = max(frame.minX, clearMinX)
            frame.origin.x = min(frame.minX, clearMaxX - frame.width)
            return frame
        }

        // Back leads and Skip trails, each centered vertically in the row and mirrored for right-to-left.
        let back = clearingWindowControls(CGRect(x: leadingX, y: rowTop + (rowHeight - backSize.height) / 2,
                                                 width: backSize.width, height: backSize.height)
            .mirrored(in: safeBounds, when: environment.isRightToLeft))
        let skip = clearingWindowControls(CGRect(x: trailingX - skipSize.width, y: rowTop + (rowHeight - skipSize.height) / 2,
                                                 width: skipSize.width, height: skipSize.height)
            .mirrored(in: safeBounds, when: environment.isRightToLeft))

        // A sheet keeps its bottom inset. A side gutter uses the usual margin to clear the home
        // indicator even when it fades back in; elsewhere the safe area supplies the clearance.
        let bottomMargin: CGFloat
        if environment.isSheet {
            bottomMargin = environment.sheetSpacing.bottomInset
        } else if hasVerticalGutter {
            bottomMargin = Self.footerEdgeMargin
        } else if environment.safeAreaInsets.bottom > 0 {
            // The home indicator's inset already keeps the button clear of it, so it rests just above it.
            bottomMargin = max(environment.safeAreaInsets.bottom, Self.footerEdgeMargin)
        } else {
            bottomMargin = 16
        }

        // Stack the primary button on that margin, with the page indicator a small gap above it, wider in a roomy sheet.
        let primaryHeight = measurements.primaryHeight(controlWidth)
        let progressHeight = ceil(measurements.progressSize(controlWidth).height)
        let primary = CGRect(x: controlX, y: environment.bounds.maxY - bottomMargin - primaryHeight,
                             width: controlWidth, height: primaryHeight)
        let indicatorGap = environment.isSheet ? environment.sheetSpacing.indicatorGap : Self.indicatorGap
        let progress = CGRect(x: controlX, y: primary.minY - indicatorGap - progressHeight,
                              width: controlWidth, height: progressHeight)

        // The page starts 8 points below the top row.
        return ControlFrames(back: back, skip: skip, progress: progress, primary: primary,
                             contentTop: rowTop + rowHeight + 8)
    }

    /// Places every control in one row, following either edge when a camera determines its position.
    private func compactFrames(in safeBounds: CGRect, beside camera: CGRect?) -> ControlFrames {
        // Screen edges share the page's margin; a camera needs only a 16-point gap. Resolve its
        // physical side before mirroring the controls for a right-to-left interface.
        let cameraIsLeading = camera.map {
            environment.isRightToLeft ? $0.midX > safeBounds.midX : $0.midX < safeBounds.midX
        }

        // Inside a sheet, the row keeps the corner inset from its edges, concentric with the rounded corners.
        let edgeInset = environment.isSheet ? environment.sheetSpacing.cornerInset : WelcomePageContentView.horizontalMargin
        let leadingInset: CGFloat = cameraIsLeading == true ? 16 : edgeInset
        let trailingInset: CGFloat = cameraIsLeading == false ? 16 : edgeInset
        let leadingX = safeBounds.minX + leadingInset
        let trailingX = safeBounds.maxX - trailingInset
        let backSize = measurements.back
        let skipSize = measurements.skip

        // Find the room left for the primary button once Back, the dots, and Skip have their space.
        let progressSize = measurements.progressSize(safeBounds.width)
        let dotInset = measurements.progressDotInset
        let progressMaxX = leadingX + backSize.width + 16 - dotInset + ceil(progressSize.width)
        let roomForPrimary = trailingX - progressMaxX - 16 - skipSize.width - 12

        // The primary button takes up to a third of the row, but never less than 120 points.
        // At large text sizes it widens past a third to keep its title on one line, as far as
        // the room beside Skip allows, so a short title like Get Started doesn't wrap.
        let preferredWidth = max(0, floor(safeBounds.width / 3), measurements.primaryWidth)
        let primaryWidth = min(preferredWidth, max(roomForPrimary, 120))
        let rowHeight = max(measurements.primaryHeight(primaryWidth), backSize.height, skipSize.height)
        let primarySize = CGSize(width: primaryWidth, height: rowHeight)

        // Center the row on the camera, or near the bottom edge, while keeping it on screen. Only a
        // camera can move the row to the top, so without one it always rests at the bottom.
        let preferredMidY = camera?.midY ?? safeBounds.maxY - compactRowGap - rowHeight / 2
        let rowMidY = max(8 + rowHeight / 2,
                         min(preferredMidY, environment.bounds.maxY - 8 - rowHeight / 2))

        // Lay the row out left to right: Back, the dots, then Skip beside the trailing primary button.
        func frame(_ size: CGSize, leadingEdge x: CGFloat) -> CGRect {
            CGRect(x: x, y: rowMidY - size.height / 2, width: size.width, height: size.height)
        }
        let back = frame(backSize, leadingEdge: leadingX)
        let primary = frame(primarySize, leadingEdge: trailingX - primarySize.width)
        let skip = frame(skipSize, leadingEdge: primary.minX - 12 - skipSize.width)
        let progress = frame(CGSize(width: ceil(progressSize.width), height: ceil(progressSize.height)),
                             leadingEdge: back.maxX + 16 - dotInset)

        // On the first page the dots slide into Back's place, with the first dot centered where Back sits.
        var progressWithoutBack = progress
        progressWithoutBack.origin.x = back.midX - 4 - dotInset

        // The page starts just below the screen's top edge, shifted a little further from a sheet's rounded top.
        let contentTop = safeBounds.minY + 8 + compactSheetContentShift

        // Mirror every frame across the row for a right-to-left interface.
        let isRightToLeft = environment.isRightToLeft
        return ControlFrames(back: back.mirrored(in: safeBounds, when: isRightToLeft),
                             skip: skip.mirrored(in: safeBounds, when: isRightToLeft),
                             progress: progress.mirrored(in: safeBounds, when: isRightToLeft),
                             primary: primary.mirrored(in: safeBounds, when: isRightToLeft),
                             contentTop: contentTop,
                             progressWithoutBack: progressWithoutBack.mirrored(in: safeBounds, when: isRightToLeft))
    }

    // MARK: - Vertical Gutter

    /// Centers Skip below the system bar and Back beside the primary button in the same column.
    private func navigationButtonFrames(at placement: (top: CGFloat, centerX: CGFloat),
                                        besidePrimary primary: CGRect) -> (back: CGRect, skip: CGRect) {
        let backSize = measurements.back
        let skipSize = measurements.skip

        // Back sits level with the primary button, centered in the gutter's column.
        let back = CGRect(x: placement.centerX - backSize.width / 2, y: primary.midY - backSize.height / 2,
                          width: backSize.width, height: backSize.height)

        // Skip sits below the system's content, but always at least 12 points above Back.
        let skipY = min(placement.top, back.minY - 12 - skipSize.height)
        let skip = CGRect(x: placement.centerX - skipSize.width / 2, y: skipY,
                          width: skipSize.width, height: skipSize.height)
        return (back, skip)
    }

    /// Moves the usable content edge to the button column, avoiding a second margin beside the gutter.
    private func contentBounds(in safeBounds: CGRect, besideGutterColumnAt centerX: CGFloat) -> CGRect {
        let columnWidth = max(measurements.back.width, measurements.skip.width)

        // Trim the side facing the gutter so the page ends where the button column begins.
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
        // Only cutouts in the gutter's upper half, such as the camera and status items, push Skip down.
        let regions = environment.occlusions.filter { $0.midY < gutter.midY }

        // Start below the lowest of them, and center on the camera, the narrowest one.
        let top = regions.map(\.maxY).reduce(gutter.minY, max)
        let centerX = regions.min(by: { $0.width < $1.width })?.midX ?? gutter.midX

        return (top + 8, centerX)
    }
}
