//
//  WelcomePageEntranceAnimator.swift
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

import BlurUIKit
import UIKit

/// Owns a page's prepared entrance and its running animations, restoring every element when
/// the effect finishes or is interrupted. The page supplies the views in their reading order.
@MainActor
internal final class WelcomePageEntranceAnimator {

    // MARK: - Animation State

    /// The prepared entrance, or `nil` once it has started or been discarded.
    private var pendingEntrance: WelcomeEntrance?

    /// The running animations, retained so a resize or dismissal can interrupt them.
    private var animators: [UIViewPropertyAnimator] = []

    /// The elements this entrance has hidden, blurred, or moved, restored when it ends.
    private var elements: [UIView] = []

    /// Whether an entrance has started. A prepared entrance stays hidden through initial layout;
    /// only a running one should be interrupted when the page's composition changes size.
    var isAnimating: Bool {
        !animators.isEmpty
    }

    /// Whether VoiceOver is running, read as the entrance prepares and starts. Tests replace it
    /// to exercise the entrance VoiceOver users get, since the system setting can't be changed there.
    var isVoiceOverRunning: @MainActor () -> Bool = { UIAccessibility.isVoiceOverRunning }

    /// Whether Reduce Motion is on, read as the entrance prepares and starts. Tests replace it to
    /// exercise the reduced entrance, since the system setting can't be changed there.
    var isReduceMotionEnabled: @MainActor () -> Bool = { UIAccessibility.isReduceMotionEnabled }

    /// How much longer each element's rise runs than its fade, as a multiple of the entrance
    /// duration. The spring's tail keeps the element drifting after it has become legible.
    private static let riseDurationMultiplier: Double = 1.6

    // MARK: - Preparation

    /// Hides, blurs, and lowers the page's elements, supplied in reading order, ready for
    /// activation to reveal them.
    func prepare(_ entrance: WelcomeEntrance, elements: [UIView]) {
        // VoiceOver focuses the heading as the page settles, which fails while it's transparent.
        guard !isVoiceOverRunning() else {
            return
        }

        pendingEntrance = entrance
        self.elements = elements
        let reducesMotion = isReduceMotionEnabled()

        // Reduce Motion prepares only the fade. Otherwise each element also starts below its
        // resting place and may be blurred until the entrance brings it into focus.
        for element in elements {
            element.alpha = 0
            element.transform = reducesMotion ? .identity : CGAffineTransform(translationX: 0, y: entrance.travel)
            if entrance.blurRadius > 0, !reducesMotion {
                element.blurRadius = entrance.blurRadius
            }
        }
    }

    // MARK: - Playback

    /// Fades and sharpens the prepared elements while a longer spring raises each into place.
    /// Reduce Motion replaces this with a short fade of every element together.
    /// Lays out `contentView` before starting, and returns the time until the last fade finishes.
    /// The rises settle shortly after, while the controller uses this span to bring in the footer.
    func start(in contentView: UIView) -> TimeInterval {
        // Activation can follow an early reveal or a swipe back. Leave the entrance running.
        guard let entrance = pendingEntrance else { return 0 }

        // Consume the prepared entrance before layout, so it can play only once.
        pendingEntrance = nil
        guard !isVoiceOverRunning(), !elements.isEmpty else {
            finish()
            return 0
        }

        // Layout must finish before creating animators. The page's resize handling then leaves
        // these prepared elements hidden rather than mistaking them for a running entrance.
        contentView.layoutIfNeeded()

        let reducesMotion = isReduceMotionEnabled()
        // UIKit expects finite, nonnegative intervals even when Reduce Motion is enabled.
        let baseDuration = entrance.duration.isFinite ? max(0, entrance.duration) : 0
        let duration = reducesMotion ? min(baseDuration, 0.4) : baseDuration
        let stagger = reducesMotion || !entrance.stagger.isFinite ? 0 : max(0, entrance.stagger)
        let span = duration + stagger * Double(elements.count - 1)

        for (index, element) in elements.enumerated() {
            reveal(element, duration: duration, delay: Double(index) * stagger, reducesMotion: reducesMotion)
        }

        // With Reduce Motion all fades end together. Otherwise the last element
        // settles last. Release every element once the entrance has finished.
        animators.last?.addCompletion { [weak self] _ in
            self?.finish()
        }

        return span
    }

    /// Reveal a single element. Register the fade before the longer spring so the
    /// final animator owns cleanup, even when there is no movement to animate.
    private func reveal(_ element: UIView, duration: TimeInterval, delay: TimeInterval, reducesMotion: Bool) {
        // Reduce Motion may have been enabled during the delay. Clear any prepared
        // movement and blur while the element is still invisible.
        if reducesMotion {
            element.transform = .identity
            element.blurRadius = 0
        }

        let fade = UIViewPropertyAnimator(duration: duration, curve: .linear) {
            element.alpha = 1
        }
        fade.startAnimation(afterDelay: delay)
        animators.append(fade)
        guard !reducesMotion else { return }

        // Let the blur clear alongside the fade, before the spring settles.
        element.setBlurRadiusAnimated(radius: 0, duration: duration, delay: delay)

        // The spring outlasts the fade, leaving a little movement after the element is legible.
        // An element with nothing to move, such as with no travel, gets no rise: UIKit finishes
        // an animator with nothing to animate at once, which would end the entrance early.
        guard element.transform != .identity else { return }
        let rise = UIViewPropertyAnimator(duration: duration * Self.riseDurationMultiplier,
                                          dampingRatio: 1) {
            element.transform = .identity
        }
        rise.startAnimation(afterDelay: delay)
        animators.append(rise)
    }

    // MARK: - Cleanup

    /// Discards a prepared entrance or stops a running one, leaving every element at rest.
    func finish() {
        pendingEntrance = nil

        // Stopped animators leave their views where they are, so restore them explicitly below.
        for animator in animators where animator.state == .active {
            animator.stopAnimation(true)
        }
        animators.removeAll()

        for element in elements {
            element.alpha = 1
            element.transform = .identity
            element.blurRadius = 0
        }
        elements.removeAll()
    }
}
