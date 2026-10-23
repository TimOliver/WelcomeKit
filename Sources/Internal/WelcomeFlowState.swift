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

/// Owns navigation, the one-time entrance animation, and uncommitted answers for a single
/// presentation of a welcome flow. Page views report changes here so completion returns every answer.
@MainActor
final class WelcomeFlowState {

    // MARK: - Internal Properties

    /// The validated pages in the order supplied by the host.
    let pages: [WelcomePage]

    /// The current page's position in the flow. New flows begin on the first page.
    private(set) var index = 0

    /// Whether a completion or skip outcome has already been produced.
    private(set) var isFinished = false

    /// Every option's current value, indexed by option ID.
    /// Explicit false values are retained so completion includes options that are off.
    private(set) var selections: [WelcomeOption.ID: Bool] = [:]

    // MARK: - Private Properties

    /// Whether the flow's single entrance animation is still available to the first page.
    private var isEntranceAnimationPending: Bool

    // MARK: - Creation

    /// Captures each option's initial selection for a validated page list.
    /// - Parameters:
    ///   - pages: The pages to display in order. An invalid configuration is a programmer
    ///     error and stops execution with a description of the problem.
    ///   - animatesEntrance: Whether the first page may animate its entrance once per presentation.
    init(pages: [WelcomePage], animatesEntrance: Bool = true) {
        if let error = Self.validate(pages) {
            preconditionFailure("WelcomeKit: \(error)")
        }

        self.pages = pages
        isEntranceAnimationPending = animatesEntrance

        // Start every option from its configured value so completion reports options that are off too.
        for option in pages.flatMap(\.options) {
            selections[option.id] = option.initiallySelected
        }
    }

    // MARK: - Configuration Validation

    /// Checks that the flow has pages and that page and option IDs are nonempty and unique.
    /// - Parameter pages: The pages to validate, in display order.
    /// - Returns: The first problem found, or `nil` when the configuration is valid.
    static func validate(_ pages: [WelcomePage]) -> WelcomeConfigurationError? {
        guard !pages.isEmpty else { return .emptyPages }

        // Page IDs identify content independently of the page's position.
        var pageIDs: Set<WelcomePage.ID> = []

        // Option IDs key the completed answers, so they must be unique across the whole flow.
        var optionIDs: Set<WelcomeOption.ID> = []

        for page in pages {
            guard !page.id.rawValue.isEmpty else { return .emptyPageID }
            guard pageIDs.insert(page.id).inserted else { return .duplicatePageID(page.id) }

            for option in page.options {
                guard !option.id.rawValue.isEmpty else { return .emptyOptionID(pageID: page.id) }
                guard optionIDs.insert(option.id).inserted else { return .duplicateOptionID(option.id) }
            }
        }

        return nil
    }

    // MARK: - Navigation

    /// Whether the current page is the final page, where completion becomes available.
    var isLastPage: Bool {
        index == pages.count - 1
    }

    /// Moves to a valid page while the flow is unfinished.
    /// - Parameter index: The destination page's position in `pages`.
    /// - Returns: Whether the destination was accepted, including the current page.
    @discardableResult
    func move(to index: Int) -> Bool {
        guard !isFinished, pages.indices.contains(index) else { return false }
        self.index = index
        return true
    }

    // MARK: - Option Selections

    /// Updates an existing option while the flow is unfinished.
    /// Unknown option IDs are ignored rather than creating new answers.
    /// - Parameters:
    ///   - value: The option's new selection state.
    ///   - optionID: The ID of the option.
    func setSelection(_ value: Bool, optionID: WelcomeOption.ID) {
        guard !isFinished, selections[optionID] != nil else { return }
        selections[optionID] = value
    }

    // MARK: - Entrance Animation

    /// Consumes the flow's single entrance animation opportunity, which belongs to the first page.
    /// - Returns: Whether the first page should animate its entrance now.
    func consumeEntranceAnimation() -> Bool {
        guard !isFinished, index == 0, isEntranceAnimationPending else { return false }
        isEntranceAnimationPending = false
        return true
    }

    // MARK: - Completion

    /// Finishes the flow from its final page and snapshots all option values.
    /// - Returns: The completed outcome, or `nil` when completion is unavailable or already handled.
    func complete() -> WelcomeOutcome? {
        guard !isFinished, isLastPage else { return nil }
        isFinished = true
        return .completed(WelcomeAnswers(values: selections))
    }

    /// Finishes the flow before its final page without returning uncommitted answers.
    /// - Returns: The skipped outcome, or `nil` on the final page or after the flow has finished.
    func skip() -> WelcomeOutcome? {
        guard !isFinished, !isLastPage else { return nil }
        isFinished = true
        return .skipped
    }
}

/// An invalid page configuration, detected when a welcome controller is created.
/// Page IDs and option IDs must each be unique across the flow.
enum WelcomeConfigurationError: Equatable, CustomStringConvertible {

    // MARK: - Configuration Errors

    /// The flow contains no pages.
    case emptyPages

    /// A page has an empty ID.
    case emptyPageID

    /// More than one page uses the supplied ID.
    case duplicatePageID(WelcomePage.ID)

    /// An option on the identified page has an empty ID.
    case emptyOptionID(pageID: WelcomePage.ID)

    /// More than one option in the flow uses the supplied ID.
    case duplicateOptionID(WelcomeOption.ID)

    // MARK: - Error Description

    /// A human-readable explanation of the invalid configuration.
    var description: String {
        switch self {
        case .emptyPages:
            return "Onboarding needs at least one page."
        case .emptyPageID:
            return "Each page needs a nonempty ID."
        case .duplicatePageID(let id):
            return "Page IDs must be unique: \(id)."
        case .emptyOptionID(let pageID):
            return "Each option on page \(pageID) needs a nonempty ID."
        case .duplicateOptionID(let id):
            return "Option IDs must be unique across the flow: \(id)."
        }
    }
}
