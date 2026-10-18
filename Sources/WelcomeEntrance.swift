//
//  WelcomeEntrance.swift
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

/// The one-time entrance animation played when the first page of a flow settles.
///
/// Each element of the page — its media, every line of its title, its body, caption, and
/// options — fades in quickly and rises into place, one after another, while a blur over the
/// page clears. The page indicator and primary button then fade in as the last elements settle.
/// Break the title with `\n` to animate its lines separately:
///
/// ```swift
/// WelcomePage(id: "welcome", title: "Welcome to\niComics")
/// ```
///
/// Reduce Motion replaces the movement and blur with a short fade, and the animation is
/// skipped entirely while VoiceOver is running so focus can land on the heading immediately.
public struct WelcomeEntrance: Equatable, Sendable {

    // MARK: - Public Properties

    /// How long each element takes to fade in. Its rise is a spring that settles shortly after
    /// the fade, so the element is still drifting subtly into place as it becomes legible.
    public var duration: TimeInterval

    /// The delay between one element starting its animation and the next.
    public var stagger: TimeInterval

    /// How far below its resting position, in points, each element starts.
    public var travel: CGFloat

    /// Whether a blur over the page clears while the elements arrive.
    public var blursContent: Bool

    // MARK: - Creation

    /// Creates an entrance animation.
    /// - Parameters:
    ///   - duration: How long each element takes to fade in; its rise settles shortly after.
    ///     Defaults to 1 second.
    ///   - stagger: The delay between consecutive elements starting. Defaults to 0.12 seconds.
    ///   - travel: How far below its resting position each element starts. Defaults to 128 points.
    ///   - blursContent: Whether a blur over the page clears during the animation. Defaults to `true`.
    public init(duration: TimeInterval = 1,
                stagger: TimeInterval = 0.12,
                travel: CGFloat = 128,
                blursContent: Bool = true) {
        self.duration = duration
        self.stagger = stagger
        self.travel = travel
        self.blursContent = blursContent
    }

    /// The default entrance: a staggered fade and rise beneath a clearing blur.
    public static let standard = WelcomeEntrance()
}
