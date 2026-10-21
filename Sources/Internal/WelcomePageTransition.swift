//
//  WelcomePageTransition.swift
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

/// The current page movement. A swipe owns navigation until it settles; button transitions
/// may be redirected by another tap and retain their destination across resizing or dismissal.
enum WelcomePageTransition: Equatable {

    /// No page movement is in progress.
    case idle

    /// A drag or its deceleration. The destination becomes known when the finger is released.
    case swiping(destination: Int?)

    /// Continue or Back is moving toward a known destination.
    case programmatic(destination: Int)

    /// The page described by the primary button, when the transition's destination is known.
    var destination: Int? {
        switch self {
        case .idle: return nil
        case .swiping(let destination): return destination
        case .programmatic(let destination): return destination
        }
    }

    /// The destination to preserve when a button transition is interrupted.
    var programmaticDestination: Int? {
        guard case .programmatic(let destination) = self else { return nil }
        return destination
    }
}
