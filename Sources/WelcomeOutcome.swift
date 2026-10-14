//
//  WelcomeOutcome.swift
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


import Foundation

/// A snapshot of every option in the flow, including explicit false values.
public struct WelcomeAnswers: Equatable, Sendable {

    // MARK: - Public Properties

    /// Every option's final selection, indexed by option ID. Unchecked options are `false`.
    public let values: [WelcomeOption.ID: Bool]

    /// The IDs of every option that was checked when the flow completed.
    public var selectedOptions: Set<WelcomeOption.ID> {
        Set(values.lazy.filter(\.value).map(\.key))
    }

    // MARK: - Answer Lookup

    /// Looks up the completed selection for an option.
    /// - Parameter optionID: The ID of an option in the flow.
    /// - Returns: The selection state, or `nil` if the flow did not include the option.
    public subscript(optionID: WelcomeOption.ID) -> Bool? {
        values[optionID]
    }
}

/// The result delivered when the user completes or skips a welcome flow.
/// The host handles dismissal, persistence, and any actions based on the result.
public enum WelcomeOutcome: Equatable, Sendable {

    /// The user activated the primary button on the final page, returning every option's current value.
    case completed(WelcomeAnswers)

    /// The user skipped the flow before its final page. Uncommitted option values are not returned.
    case skipped
}
