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

/// An invalid page configuration detected when a welcome controller is created.
/// Page IDs must be unique across the flow; option IDs must be unique within their own page.
public enum WelcomeConfigurationError: Error, Equatable, LocalizedError {

    // MARK: - Configuration Errors

    /// The flow contains no pages.
    case emptyPages

    /// A page has an empty ID.
    case emptyPageID

    /// More than one page uses the supplied ID.
    case duplicatePageID(String)

    /// An option on the identified page has an empty ID.
    case emptyOptionID(pageID: String)

    /// More than one option on the identified page uses the supplied option ID.
    case duplicateOptionID(pageID: String, optionID: String)

    // MARK: - Error Description

    /// A human-readable explanation of the invalid configuration.
    public var errorDescription: String? {
        switch self {
        case .emptyPages:
            return "Onboarding needs at least one page."
        case .emptyPageID:
            return "Each page needs a nonempty ID."
        case .duplicatePageID(let id):
            return "Page IDs must be unique: \(id)."
        case .emptyOptionID(let pageID):
            return "Each option on page \(pageID) needs a nonempty ID."
        case .duplicateOptionID(let pageID, let optionID):
            return "Option IDs must be unique within page \(pageID): \(optionID)."
        }
    }
}
