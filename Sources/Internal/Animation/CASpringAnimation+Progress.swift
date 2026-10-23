//
//  CASpringAnimation+Progress.swift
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

import QuartzCore

extension CASpringAnimation {

    /// How far the spring has carried its value toward the target after a time, as a share of
    /// the distance: zero at the start, one at the target, and briefly beyond one if it overshoots.
    /// - Parameter time: The time since the animation began, in seconds.
    /// - Returns: The spring's progress at that time.
    func progress(at time: TimeInterval) -> Double {
        // Describe the spring's motion by its natural frequency and damping ratio. The initial
        // velocity is a share of the distance per second, which moves the remaining displacement
        // toward zero.
        let frequency = (Double(stiffness) / Double(mass)).squareRoot()
        let ratio = Double(damping) / (2 * (Double(stiffness) * Double(mass)).squareRoot())
        let velocity = Double(initialVelocity)
        let t = max(0, time)

        // The displacement starts at one and decays to zero, following one of the three shapes
        // of a damped spring.
        // Ratios within rounding of one count as critical, since the underdamped and overdamped
        // forms divide by a frequency that vanishes there.
        let displacement: Double
        if abs(ratio - 1) < 1e-6 {
            // A critically damped spring, as UIKit uses for a damping ratio of 1, arrives without overshooting.
            displacement = exp(-frequency * t) * (1 + (frequency - velocity) * t)
        } else if ratio < 1 {
            // An underdamped spring oscillates about the target as it settles.
            let dampedFrequency = frequency * (1 - ratio * ratio).squareRoot()
            let sine = (ratio * frequency - velocity) / dampedFrequency
            displacement = exp(-ratio * frequency * t) * (cos(dampedFrequency * t) + sine * sin(dampedFrequency * t))
        } else {
            // An overdamped spring creeps in more slowly, as the sum of two decaying terms.
            let root = (ratio * ratio - 1).squareRoot()
            let fast = -frequency * (ratio + root)
            let slow = -frequency * (ratio - root)
            let slowShare = (-velocity - fast) / (slow - fast)
            displacement = slowShare * exp(slow * t) + (1 - slowShare) * exp(fast * t)
        }
        return 1 - displacement
    }

    /// The first time the spring carries its value a share of the way to the target.
    /// - Parameter share: The share of the distance, between zero and one.
    /// - Returns: The time in seconds since the animation began, or `nil` if the spring doesn't
    ///   reach that share before it settles.
    func time(toReach share: Double) -> TimeInterval? {
        // Step through the spring's motion at a fine interval, well below a frame at 120 Hz.
        let step = 1.0 / 480
        var time: TimeInterval = 0
        while time <= settlingDuration {
            if progress(at: time) >= share {
                return time
            }
            time += step
        }
        return nil
    }
}
