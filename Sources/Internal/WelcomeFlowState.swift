//
//  WelcomeFlowState.swift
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

/// Owns navigation and uncommitted answers for a single presentation of a welcome flow.
/// Page views report changes here so completion returns every answer.
@MainActor
final class WelcomeFlowState {

    // MARK: - Internal Properties

    /// The validated pages in the order supplied by the host.
    let pages: [WelcomePage]

    /// The current page's position in the flow. New flows begin on the first page.
    private(set) var index = 0

    /// The accepted outcome determines the dismissal animation even during a page change.
    private(set) var outcome: WelcomeOutcome?

    /// Whether the flow has already reported its result.
    var isFinished: Bool { outcome != nil }

    /// Every option's current value, indexed by option ID.
    /// Explicit false values are retained so completion includes options that are off.
    private(set) var selections: [WelcomeOption.ID: Bool] = [:]

    // MARK: - Creation

    /// Captures each option's initial selection for a validated page list. An invalid
    /// configuration is a programmer error and stops execution with a description of the problem.
    init(pages: [WelcomePage]) {
        if let problem = Self.validationFailure(pages) {
            preconditionFailure("WelcomeKit: \(problem)")
        }

        self.pages = pages

        // Start every option from its configured value so completion reports options that are off too.
        for option in pages.flatMap(\.options) {
            selections[option.id] = option.initiallySelected
        }
    }

    // MARK: - Configuration Validation

    /// Checks that the flow has pages and that page and option IDs are nonempty and unique.
    /// Returns a message naming the first problem found, including the offending ID where there
    /// is one, or `nil` when the configuration is valid.
    static func validationFailure(_ pages: [WelcomePage]) -> String? {
        guard !pages.isEmpty else { return "Onboarding needs at least one page." }

        // Page IDs identify content independently of the page's position.
        var pageIDs: Set<WelcomePage.ID> = []

        // Option IDs key the completed answers, so they must be unique across the whole flow.
        var optionIDs: Set<WelcomeOption.ID> = []

        for page in pages {
            guard !page.id.rawValue.isEmpty else { return "Each page needs a nonempty ID." }
            guard pageIDs.insert(page.id).inserted else { return "Page IDs must be unique: \(page.id)." }

            for option in page.options {
                guard !option.id.rawValue.isEmpty else { return "Each option on page \(page.id) needs a nonempty ID." }
                guard optionIDs.insert(option.id).inserted else {
                    return "Option IDs must be unique across the flow: \(option.id)."
                }
            }
        }

        return nil
    }

    // MARK: - Navigation

    /// Whether the current page is the final page, where completion becomes available.
    var isLastPage: Bool {
        index == pages.count - 1
    }

    /// Moves to a valid page while the flow is unfinished, returning whether the move was accepted.
    /// Moving to the current page counts as accepted.
    @discardableResult
    func move(to index: Int) -> Bool {
        guard !isFinished, pages.indices.contains(index) else { return false }
        self.index = index
        return true
    }

    // MARK: - Option Selections

    /// Updates an existing option while the flow is unfinished.
    /// Unknown option IDs are ignored rather than creating new answers.
    func setSelection(_ value: Bool, optionID: WelcomeOption.ID) {
        guard !isFinished, selections[optionID] != nil else { return }
        selections[optionID] = value
    }

    // MARK: - Completion

    /// Finishes the flow from its final page and snapshots all option values.
    /// Returns `nil` when completion is unavailable or already handled.
    func complete() -> WelcomeOutcome? {
        guard !isFinished, isLastPage else { return nil }
        outcome = .completed(WelcomeAnswers(values: selections))
        return outcome
    }

    /// Accepts Skip while returning from the final page, when its button has already reappeared.
    /// A settled final page still requires an explicit completion.
    func skip(leavingLastPage: Bool = false) -> WelcomeOutcome? {
        guard !isFinished, !isLastPage || leavingLastPage else { return nil }
        outcome = .skipped
        return outcome
    }
}
