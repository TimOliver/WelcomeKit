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

    /// The corner radius of a floating sheet, concentric with navigation buttons of a height
    /// inset by a distance from its edges.
    static func sheetCornerRadius(buttonHeight: CGFloat, inset: CGFloat = sheetCornerInset) -> CGFloat {
        inset + buttonHeight / 2
    }

    // MARK: - Inputs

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
        let back: CGRect
        let skip: CGRect
        let progress: CGRect
        let primary: CGRect

        /// Use the same Skip style for display that supplied the frame during measurement.
        let showsSkipIcon: Bool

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

        /// The space one page lays out in, clear of these controls, including the navigation row it
        /// may rise into rather than scroll. The obstacles are Back and Skip's frames where each is
        /// visible on the page, ignored when a side gutter keeps them beside the page.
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
        return rowsLayout()
    }

    /// Standard and gutter layouts share a footer. A visible side bar changes the
    /// available width and the navigation buttons, so resolve its column first.
    private func rowsLayout() -> Result {
        let safeBounds = environment.safeBounds
        let gutter = environment.verticalGutter.map { gutterPlacement(in: $0) }
        let pageBounds = gutter.map { contentBounds(in: safeBounds, besideGutterColumnAt: $0.centerX) } ?? safeBounds
        let footer = footerFrames(in: pageBounds, hasVerticalGutter: gutter != nil)

        // Compute only the navigation frames that will be displayed. In a gutter
        // Back aligns with the primary button and the page can use the top row.
        let navigation: (back: CGRect, skip: CGRect)
        let contentTop: CGFloat
        if let gutter {
            navigation = navigationButtonFrames(at: gutter, besidePrimary: footer.primary)
            contentTop = safeBounds.minY + 8
        } else {
            navigation = navigationRowFrames()
            contentTop = max(navigation.back.maxY, navigation.skip.maxY) + 8
        }
        let frames = ControlFrames(back: navigation.back, skip: navigation.skip,
                                   progress: footer.progress, primary: footer.primary, showsSkipIcon: gutter != nil)

        // The footer's background starts a little above its highest control, and the page ends a
        // little above that.
        let footerTop = min(frames.progress.minY, frames.primary.minY) - 4
        return Result(controls: frames, background: footerBackground(from: footerTop),
                      contentInsets: contentInsets(top: contentTop, bottom: footerTop - 4, pageBounds: pageBounds),
                      navigationRowTop: environment.safeBounds.minY, isAtTop: false,
                      hasVerticalGutter: gutter != nil)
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

        let barBounds = compactBarBounds(beside: camera, in: hiddenBarStrip)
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
            contentTop = safeBounds.minY + 8 + compactSheetContentShift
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

    /// Let the row use a hidden system bar's strip up to the edge of its camera.
    private func compactBarBounds(beside camera: CGRect?, in strip: CGRect?) -> CGRect {
        var bounds = environment.safeBounds
        guard let camera, let strip else { return bounds }
        if strip.minX >= bounds.maxX {
            bounds.size.width = max(0, camera.minX - bounds.minX)
        } else {
            bounds.size.width = max(0, bounds.maxX - camera.maxX)
            bounds.origin.x = camera.maxX
        }
        return bounds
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

    /// Places Back and Skip above the page, inside the window's navigation margins.
    private func navigationRowFrames() -> (back: CGRect, skip: CGRect) {
        // The top row is tall enough for both buttons, and moves inside a sheet's rounded corners.
        let backSize = measurements.back
        let skipSize = measurements.skip.title
        let rowHeight = max(44, backSize.height, skipSize.height)
        let row = environment.navigationBounds

        // A split-screen pane can have rounded corners and no top safe area.
        // Count any status bar toward the minimum gap. Sheets keep their own inset.
        let rowTop = environment.isSheet
            ? row.minY + environment.sheetSpacing.cornerInset
            : max(row.minY, environment.bounds.minY + 20)

        // Mirror inside the available span so window controls keep their physical corner.
        let back = CGRect(x: row.minX, y: rowTop + (rowHeight - backSize.height) / 2,
                          width: backSize.width, height: backSize.height)
            .mirrored(in: row, when: environment.isRightToLeft)
        let skip = CGRect(x: row.maxX - skipSize.width, y: rowTop + (rowHeight - skipSize.height) / 2,
                          width: skipSize.width, height: skipSize.height)
            .mirrored(in: row, when: environment.isRightToLeft)

        return (back, skip)
    }

    /// Stacks the indicator above the primary button, centered within the page's width.
    private func footerFrames(in safeBounds: CGRect, hasVerticalGutter: Bool) -> (progress: CGRect, primary: CGRect) {
        // The footer follows the flow's maximum width, independent of individual page margins.
        let controlWidth = min(max(200, maximumContentWidth), max(0, safeBounds.width - Self.footerEdgeMargin * 2))
        let controlX = safeBounds.midX - controlWidth / 2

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

        return (progress, primary)
    }

    /// Places every control in one row, following either edge when a camera determines its position.
    private func compactFrames(in safeBounds: CGRect, beside camera: CGRect?) -> ControlFrames {
        // Use the standard margin at screen edges and a 16-point gap by a camera. Resolve its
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
        let dotInset = measurements.progressDotInset
        let progressX = leadingX + backSize.width + 16 - dotInset

        // Always reserve Back so Skip doesn't change style during a swipe.
        // Leave 16 points after the dots and 12 between Skip and the primary button.
        let sizes = compactSizes(availableWidth: trailingX - progressX - 16 - 12, rowWidth: safeBounds.width)
        let rowHeight = sizes.primary.height

        // Center the row on the camera, or near the bottom edge, while keeping it on screen. Only a
        // camera can move the row to the top, so without one it always rests at the bottom.
        let preferredMidY = camera?.midY ?? safeBounds.maxY - compactRowGap - rowHeight / 2
        let rowMidY = max(8 + rowHeight / 2,
                         min(preferredMidY, environment.bounds.maxY - 8 - rowHeight / 2))

        /// Centers one control vertically before the entire row is mirrored for reading direction.
        func frame(_ size: CGSize, leadingEdge x: CGFloat) -> CGRect {
            CGRect(x: x, y: rowMidY - size.height / 2, width: size.width, height: size.height)
        }
        let back = frame(backSize, leadingEdge: leadingX)
        let primary = frame(sizes.primary, leadingEdge: trailingX - sizes.primary.width)
        let skip = frame(sizes.skip, leadingEdge: primary.minX - 12 - sizes.skip.width)
        let progress = frame(sizes.progress, leadingEdge: progressX)

        // On the first page the dots slide into Back's place, with the first dot centered where Back sits.
        var progressWithoutBack = progress
        progressWithoutBack.origin.x = back.midX - 4 - dotInset

        // Mirror every frame across the row for a right-to-left interface.
        let isRightToLeft = environment.isRightToLeft
        return ControlFrames(back: back.mirrored(in: safeBounds, when: isRightToLeft),
                             skip: skip.mirrored(in: safeBounds, when: isRightToLeft),
                             progress: progress.mirrored(in: safeBounds, when: isRightToLeft),
                             primary: primary.mirrored(in: safeBounds, when: isRightToLeft),
                             showsSkipIcon: sizes.showsSkipIcon,
                             progressWithoutBack: progressWithoutBack.mirrored(in: safeBounds, when: isRightToLeft))
    }

    /// Allocate the remaining row width to the dots, Skip and the primary button.
    /// Keep the full row width for UIKit's preferred sizes and the one-third button target.
    private func compactSizes(availableWidth: CGFloat, rowWidth: CGFloat)
        -> (progress: CGSize, skip: CGSize, primary: CGSize, showsSkipIcon: Bool) {
        let progressSize = measurements.progressSize(rowWidth)
        let preferredProgressWidth = ceil(progressSize.width)
        let minimumPrimaryWidth: CGFloat = 120
        let roomForSkip = availableWidth - preferredProgressWidth - minimumPrimaryWidth
        let showsSkipIcon = measurements.skip.title.width > roomForSkip
        let skipSize = showsSkipIcon ? measurements.skip.icon : measurements.skip.title

        // If the chevron still leaves too little room, UIPageControl condenses its dots
        // to fit the remaining width while keeping the current page visible.
        let remainingWidth = availableWidth - skipSize.width
        let progressWidth = min(preferredProgressWidth, max(0, remainingWidth - minimumPrimaryWidth))

        // The primary button takes up to a third of the row, but never less than 120 points.
        // At large text sizes it widens past a third to keep its title on one line, as far as
        // the room beside Skip allows, so a short title like Get Started doesn't wrap.
        let preferredWidth = max(floor(rowWidth / 3), measurements.primaryWidth)
        let primaryWidth = max(minimumPrimaryWidth, min(preferredWidth, remainingWidth - progressWidth))
        let rowHeight = max(measurements.primaryHeight(primaryWidth), measurements.back.height, skipSize.height)
        let primarySize = CGSize(width: primaryWidth, height: rowHeight)
        return (CGSize(width: progressWidth, height: ceil(progressSize.height)), skipSize, primarySize, showsSkipIcon)
    }

    // MARK: - Vertical Gutter

    /// Centers Skip below the system bar and Back beside the primary button in the same column.
    private func navigationButtonFrames(at placement: (top: CGFloat, centerX: CGFloat),
                                        besidePrimary primary: CGRect) -> (back: CGRect, skip: CGRect) {
        let backSize = measurements.back
        let skipSize = measurements.skip.icon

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
        let columnWidth = max(measurements.back.width, measurements.skip.icon.width)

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
