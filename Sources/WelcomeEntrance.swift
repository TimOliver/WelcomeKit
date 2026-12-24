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

/// The one-time entrance animation for the first page of a flow.
///
/// Each element of the page — its media, every line of its title, its body, caption, and
/// options — fades in and sharpens from a blur while rising into place, one after another.
/// Skip starts fading in shortly before the page indicator and primary button.
/// Break the title with `\n` to animate its lines separately.
///
/// ```swift
/// WelcomePage(id: "welcome", title: "Welcome to\nMy Library")
/// ```
public struct WelcomeEntrance: Equatable, Sendable {

    // MARK: - Public Properties

    /// Seconds from the start of an animated presentation until the first page begins to appear.
    /// For a nonanimated launch, the delay starts once the controller has appeared and its scene
    /// is active. The first page and its media wait together. VoiceOver skips the pause and entrance.
    public var delay: TimeInterval

    /// How long each element takes to fade in and sharpen. Its rise is a spring that settles
    /// shortly after, so the element is still drifting subtly into place as it becomes legible.
    public var duration: TimeInterval

    /// The delay between one element starting its animation and the next.
    public var stagger: TimeInterval

    /// How far below its resting position, in points, each element starts.
    public var travel: CGFloat

    /// The gaussian blur radius, in points, each element starts with and clears as it fades in.
    /// Zero leaves the elements sharp throughout.
    public var blurRadius: CGFloat

    // MARK: - Creation

    /// Creates an entrance animation.
    /// - Parameters:
    ///   - delay: The initial pause before the first element appears. Defaults to zero.
    ///   - duration: How long each element takes to fade in and sharpen; its rise settles shortly after.
    ///     Defaults to 1 second.
    ///   - stagger: The delay between consecutive elements starting. Defaults to 0.12 seconds.
    ///   - travel: How far below its resting position each element starts. Defaults to 128 points.
    ///   - blurRadius: The blur radius each element starts with, or zero for none. Defaults to 24 points.
    public init(delay: TimeInterval = 0,
                duration: TimeInterval = 1,
                stagger: TimeInterval = 0.12,
                travel: CGFloat = 128,
                blurRadius: CGFloat = 24) {
        self.delay = delay
        self.duration = duration
        self.stagger = stagger
        self.travel = travel
        self.blurRadius = blurRadius
    }

    /// The default entrance: a staggered fade and rise, with each element sharpening from a blur.
    public static let standard = WelcomeEntrance()
}

// MARK: - Entrance Timing

extension WelcomeEntrance {

    /// Waits for a foreground scene before counting down the host's entrance delay.
    /// If the scene is inactive when the delay ends, wait for activation and try again.
    /// The caller owns cancellation and must check it before revealing any views.
    @MainActor
    static func waitForAppearance(in scene: UIScene?, delay: TimeInterval) async {
        while !Task.isCancelled {
            if let scene, scene.activationState != .foregroundActive {
                let activations = NotificationCenter.default.notifications(
                    named: UIScene.didActivateNotification, object: scene
                )
                for await _ in activations { break }
                continue
            }

            // VoiceOver may have started while the scene was inactive.
            if !UIAccessibility.isVoiceOverRunning {
                await pause(for: delay)
            }
            if scene == nil || scene?.activationState == .foregroundActive { return }
        }
    }

    /// Sleeps for a host-supplied interval on iOS 15 and later. Invalid intervals
    /// skip the pause so conversion to unsigned nanoseconds can never trap.
    static func pause(for seconds: TimeInterval) async {
        guard seconds > 0, let nanoseconds = UInt64(exactly: (seconds * 1_000_000_000).rounded()) else { return }
        try? await Task.sleep(nanoseconds: nanoseconds)
    }
}
