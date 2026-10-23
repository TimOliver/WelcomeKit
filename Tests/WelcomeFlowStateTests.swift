import XCTest
@testable import WelcomeKit

final class WelcomeFlowStateTests: XCTestCase {

    // MARK: - Configuration Validation

    @MainActor
    func testRejectsAnEmptyFlow() {
        XCTAssertEqual(WelcomeFlowState.validate([]), .emptyPages)
    }

    @MainActor
    func testRejectsAnEmptyPageID() {
        XCTAssertEqual(WelcomeFlowState.validate([page("")]), .emptyPageID)
    }

    @MainActor
    func testRejectsDuplicatePageIDs() {
        XCTAssertEqual(WelcomeFlowState.validate([page("same"), page("same")]), .duplicatePageID("same"))
    }

    @MainActor
    func testRejectsAnEmptyOptionID() {
        let pages = [optionsPage("settings", choices: [option("", selected: false)])]

        XCTAssertEqual(WelcomeFlowState.validate(pages), .emptyOptionID(pageID: "settings"))
    }

    @MainActor
    func testRejectsDuplicateOptionIDsWhenTheFirstValueIsFalse() {
        let pages = [optionsPage("settings", choices: [
            option("sync", selected: false), option("sync", selected: true)
        ])]

        XCTAssertEqual(WelcomeFlowState.validate(pages), .duplicateOptionID("sync"))
    }

    @MainActor
    func testRejectsDuplicateOptionIDsOnDifferentPages() {
        let pages = [
            optionsPage("first", choices: [option("enabled", selected: true)]),
            optionsPage("second", choices: [option("enabled", selected: false)])
        ]

        XCTAssertEqual(WelcomeFlowState.validate(pages), .duplicateOptionID("enabled"))
    }

    @MainActor
    func testAcceptsUniquePageIDsAndOptionIDs() {
        let pages = [
            page("intro"),
            optionsPage("first", choices: [option("sync", selected: true)]),
            optionsPage("second", choices: [option("analytics", selected: false)])
        ]

        XCTAssertNil(WelcomeFlowState.validate(pages))
    }

    func testConfigurationErrorsNameTheProblemAndTheOffendingID() {
        // The controller stops with these messages, so each must say what to fix and where.
        XCTAssertEqual(WelcomeConfigurationError.emptyPages.description, "Onboarding needs at least one page.")
        XCTAssertEqual(WelcomeConfigurationError.emptyPageID.description, "Each page needs a nonempty ID.")
        XCTAssertEqual(WelcomeConfigurationError.duplicatePageID("intro").description,
                       "Page IDs must be unique: intro.")
        XCTAssertEqual(WelcomeConfigurationError.emptyOptionID(pageID: "settings").description,
                       "Each option on page settings needs a nonempty ID.")
        XCTAssertEqual(WelcomeConfigurationError.duplicateOptionID("sync").description,
                       "Option IDs must be unique across the flow: sync.")
    }

    // MARK: - Identifiers

    func testIdentifiersFromRawValuesMatchTheirLiterals() {
        // An ID built at runtime, such as from stored answers, equals the same literal.
        let pageID = WelcomePage.ID(rawValue: "intro")
        let optionID = WelcomeOption.ID(rawValue: "sync")
        XCTAssertEqual(pageID, "intro")
        XCTAssertEqual(optionID, "sync")
        XCTAssertEqual(pageID.rawValue, "intro")
        XCTAssertEqual(optionID.description, "sync")
    }

    // MARK: - Pending Answers

    @MainActor
    func testInitialAnswersIncludeBothCheckedAndUncheckedOptions() {
        // Build a flow with a plain page, an options page, and an options page with no choices.
        let state = WelcomeFlowState(pages: [
            page("intro"),
            optionsPage("settings", choices: [
                option("sync", selected: true), option("analytics", selected: false)
            ]),
            optionsPage("empty", choices: [])
        ])

        // A new flow starts on the first page with every option's initial value.
        XCTAssertEqual(state.index, 0)
        XCTAssertFalse(state.isFinished)
        XCTAssertFalse(state.isLastPage)
        XCTAssertEqual(state.selections, ["sync": true, "analytics": false])
    }

    @MainActor
    func testAnswersSurviveBackwardNavigationAndCompletionIncludesUncheckedValues() throws {
        let state = WelcomeFlowState(pages: [
            optionsPage("library", choices: [
                option("sync", selected: true), option("samples", selected: false)
            ]),
            optionsPage("privacy", choices: [option("analytics", selected: false)]),
            page("finish")
        ])

        // Answers changed on two pages are kept after moving back to the first.
        state.setSelection(false, optionID: "sync")
        state.setSelection(true, optionID: "samples")
        XCTAssertTrue(state.move(to: 1))
        state.setSelection(true, optionID: "analytics")
        XCTAssertTrue(state.move(to: 0))
        XCTAssertEqual(state.selections, ["sync": false, "samples": true, "analytics": true])

        // After one more edit, completing on the last page produces the answers.
        state.setSelection(false, optionID: "samples")
        XCTAssertTrue(state.move(to: 2))
        let result = try XCTUnwrap(state.complete())
        guard case .completed(let answers) = result else {
            return XCTFail("The last page should produce completed answers.")
        }

        // The answers include unchecked values, and only checked ones count as selected.
        XCTAssertEqual(answers.values, ["sync": false, "samples": false, "analytics": true])
        XCTAssertEqual(answers["sync"], false)
        XCTAssertEqual(answers["analytics"], true)
        XCTAssertNil(answers["unknown"])
        XCTAssertEqual(answers.selectedOptions, ["analytics"])
    }

    // MARK: - Invalid State Changes

    @MainActor
    func testOutOfRangeNavigationLeavesTheCurrentPageUnchanged() {
        let state = WelcomeFlowState(pages: [page("first"), page("last")])

        // Moving before the first page is refused.
        XCTAssertFalse(state.move(to: -1))
        XCTAssertEqual(state.index, 0)

        // Moving past the last page is refused, leaving the flow on the last page.
        XCTAssertTrue(state.move(to: 1))
        XCTAssertFalse(state.move(to: 2))
        XCTAssertEqual(state.index, 1)
        XCTAssertTrue(state.isLastPage)

        // Valid moves still work afterward.
        XCTAssertTrue(state.move(to: 0))
        XCTAssertFalse(state.isLastPage)
    }

    @MainActor
    func testUnknownSelectionIDsCannotCreateAnswers() {
        let state = WelcomeFlowState(pages: [
            page("intro"),
            optionsPage("settings", choices: [option("sync", selected: false)])
        ])

        state.setSelection(true, optionID: "missing")

        XCTAssertEqual(state.selections, ["sync": false])
    }

    // MARK: - Flow Completion

    @MainActor
    func testCompletionIsAvailableOnlyOnTheLastPageAndCanHappenOnlyOnce() {
        let state = WelcomeFlowState(pages: [
            page("intro"),
            optionsPage("settings", choices: [option("sync", selected: true)])
        ])

        // Completion is refused before the last page.
        XCTAssertNil(state.complete())
        XCTAssertFalse(state.isFinished)

        // On the last page, completion reports the answers and finishes the flow.
        XCTAssertTrue(state.move(to: 1))
        XCTAssertEqual(state.complete(), .completed(WelcomeAnswers(values: ["sync": true])))
        XCTAssertTrue(state.isFinished)

        // A finished flow refuses further outcomes, navigation, and edits.
        XCTAssertNil(state.complete())
        XCTAssertNil(state.skip())
        XCTAssertFalse(state.move(to: 0))
        state.setSelection(false, optionID: "sync")
        XCTAssertEqual(state.selections["sync"], true)
    }

    @MainActor
    func testSkipProducesNoAnswersAndPreventsLaterCompletionOrMutation() {
        let state = WelcomeFlowState(pages: [
            optionsPage("settings", choices: [option("sync", selected: false)]),
            page("last")
        ])
        state.setSelection(true, optionID: "sync")

        // Skipping reports no answers and finishes the flow.
        XCTAssertEqual(state.skip(), .skipped)
        XCTAssertTrue(state.isFinished)

        // A skipped flow refuses further outcomes, navigation, and edits.
        XCTAssertNil(state.skip())
        XCTAssertNil(state.complete())
        XCTAssertFalse(state.move(to: 1))
        XCTAssertEqual(state.index, 0)
        state.setSelection(false, optionID: "sync")
        XCTAssertEqual(state.selections["sync"], true)
    }

    @MainActor
    func testSkipIsUnavailableOnTheLastPageWithoutFinishingTheFlow() {
        let state = WelcomeFlowState(pages: [page("first"), page("last")])
        XCTAssertTrue(state.move(to: 1))

        // Skip is refused on the last page, leaving the flow open.
        XCTAssertNil(state.skip())
        XCTAssertFalse(state.isFinished)

        // Back on an earlier page, Skip works again.
        XCTAssertTrue(state.move(to: 0))
        XCTAssertEqual(state.skip(), .skipped)
    }

    @MainActor
    func testSinglePageFlowCanCompleteButCannotSkip() {
        let state = WelcomeFlowState(pages: [page("only")])

        XCTAssertTrue(state.isLastPage)
        XCTAssertNil(state.skip())
        XCTAssertFalse(state.isFinished)
        XCTAssertEqual(state.complete(), .completed(WelcomeAnswers(values: [:])))
        XCTAssertFalse(state.consumeEntranceAnimation())
    }

    // MARK: - Presentation State

    @MainActor
    func testNewPresentationUsesSuppliedInitialValuesAgain() {
        let pages = [
            optionsPage("settings", choices: [
                option("sync", selected: true), option("analytics", selected: false)
            ]),
            page("finish")
        ]

        // Change every answer in one presentation and complete it.
        let firstPresentation = WelcomeFlowState(pages: pages)
        firstPresentation.setSelection(false, optionID: "sync")
        firstPresentation.setSelection(true, optionID: "analytics")
        XCTAssertTrue(firstPresentation.move(to: 1))
        XCTAssertNotNil(firstPresentation.complete())

        let nextPresentation = WelcomeFlowState(pages: pages)

        // A new presentation of the same pages starts over from the supplied initial values.
        XCTAssertEqual(nextPresentation.index, 0)
        XCTAssertFalse(nextPresentation.isFinished)
        XCTAssertEqual(nextPresentation.selections, ["sync": true, "analytics": false])
    }

    // MARK: - Entrance Animation

    @MainActor
    func testEntranceAnimationRunsOncePerPresentationOnTheFirstPage() {
        let pages = [page("first"), page("second"), page("third")]
        let state = WelcomeFlowState(pages: pages)

        // The first request runs the animation, and later ones refuse it, even back on the first page.
        XCTAssertTrue(state.consumeEntranceAnimation())
        XCTAssertFalse(state.consumeEntranceAnimation())
        XCTAssertTrue(state.move(to: 1))
        XCTAssertFalse(state.consumeEntranceAnimation())
        XCTAssertTrue(state.move(to: 0))
        XCTAssertFalse(state.consumeEntranceAnimation())

        // A new presentation runs it again.
        let nextPresentation = WelcomeFlowState(pages: pages)
        XCTAssertTrue(nextPresentation.consumeEntranceAnimation())
    }

    @MainActor
    func testEntranceAnimationWaitsForTheFirstPageWhenTheFlowStartsElsewhere() {
        let state = WelcomeFlowState(pages: [page("first"), page("second")])

        XCTAssertTrue(state.move(to: 1))
        XCTAssertFalse(state.consumeEntranceAnimation())
        XCTAssertTrue(state.move(to: 0))
        XCTAssertTrue(state.consumeEntranceAnimation())
    }

    @MainActor
    func testEntranceAnimationCanBeDisabledForTheFlow() {
        let state = WelcomeFlowState(pages: [page("first"), page("second")], animatesEntrance: false)

        XCTAssertFalse(state.consumeEntranceAnimation())
        XCTAssertTrue(state.move(to: 1))
        XCTAssertTrue(state.move(to: 0))
        XCTAssertFalse(state.consumeEntranceAnimation())
    }

    @MainActor
    func testEntranceAnimationIsUnavailableAfterTheFlowFinishes() {
        let state = WelcomeFlowState(pages: [page("only")])

        XCTAssertNotNil(state.complete())
        XCTAssertFalse(state.consumeEntranceAnimation())
    }

    // MARK: - Page Fixtures

    @MainActor
    private func page(_ id: WelcomePage.ID) -> WelcomePage {
        WelcomePage(id: id, title: .plain(id.rawValue))
    }

    @MainActor
    private func optionsPage(_ id: WelcomePage.ID, choices: [WelcomeOption]) -> WelcomePage {
        WelcomePage(id: id, title: .plain(id.rawValue), options: choices)
    }

    private func option(_ id: WelcomeOption.ID, selected: Bool) -> WelcomeOption {
        WelcomeOption(id: id, title: id.rawValue, initiallySelected: selected)
    }
}
