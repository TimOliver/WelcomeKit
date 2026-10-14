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
public struct WelcomeAnswers: Equatable {

    // MARK: - Public Properties

    /// Option values indexed first by page ID and then by option ID.
    /// Pages without any options do not have an entry.
    public let values: [String: [String: Bool]]

    // MARK: - Answer Lookup

    /// Looks up the completed selection for an option on a specific page.
    /// - Parameters:
    ///   - pageID: The ID of the page containing the option.
    ///   - optionID: The ID of the option within that page.
    /// - Returns: The selection state, or `nil` if the page or option has no recorded value.
    public subscript(pageID: String, optionID: String) -> Bool? {
        values[pageID]?[optionID]
    }
}

/// The result delivered when the user completes or skips a welcome flow.
/// The host handles dismissal, persistence, and any actions based on the result.
public enum WelcomeOutcome: Equatable {

    /// The user activated the primary button on the final page, returning every option's current value.
    case completed(WelcomeAnswers)

    /// The user skipped the flow before its final page. Uncommitted option values are not returned.
    case skipped
}
