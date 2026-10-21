import Foundation
import XCTest
@testable import WelcomeKit

final class WelcomeStringsTests: XCTestCase {

    // MARK: - Bundled Resources

    func testResourceBundleIncludesEverySupportedLanguage() throws {
        let bundle = try XCTUnwrap(WelcomeLocalization.bundle)

        XCTAssertEqual(Set(bundle.localizations), Set(expectedTranslations.keys))
        XCTAssertEqual(bundle.developmentLocalization, "en")
    }

    func testEveryLanguageContainsTheCompleteNavigationTable() throws {
        let bundle = try XCTUnwrap(WelcomeLocalization.bundle)

        for (language, expectedStrings) in expectedTranslations {
            // Read each table directly so a missing translation cannot pass through English fallback.
            let directory = try XCTUnwrap(bundle.url(forResource: language, withExtension: "lproj"))
            let tableURL = directory.appendingPathComponent("WelcomeKit.strings")
            let data = try Data(contentsOf: tableURL)
            let table = try PropertyListSerialization.propertyList(from: data, options: [], format: nil)
            let translations = try XCTUnwrap(table as? [String: String])

            XCTAssertEqual(translations, expectedStrings, "Incorrect navigation copy for \(language).")
        }
    }

    // MARK: - Localized Defaults

    func testDefaultTitlesUseTheSelectedBundledLocalization() throws {
        let bundle = try XCTUnwrap(WelcomeLocalization.bundle)
        let strings = WelcomeStrings()

        // Each default title matches the bundle's translation for the current language.
        XCTAssertEqual(strings.back, bundle.localizedString(forKey: "Back", value: nil, table: "WelcomeKit"))
        XCTAssertEqual(strings.skip, bundle.localizedString(forKey: "Skip", value: nil, table: "WelcomeKit"))
        XCTAssertEqual(strings.continue,
                       bundle.localizedString(forKey: "Continue", value: nil, table: "WelcomeKit"))
        XCTAssertEqual(strings.getStarted,
                       bundle.localizedString(forKey: "Get Started", value: nil, table: "WelcomeKit"))
    }

    func testMissingTranslationUsesTheSuppliedFallback() {
        let result = WelcomeLocalization.string("Missing test translation", fallback: "Fallback title")

        XCTAssertEqual(result, "Fallback title")
    }

    // MARK: - Host Overrides

    func testIndividualOverridesPreserveTheOtherLocalizedDefaults() {
        // Build the defaults and one set of strings overriding each title in turn.
        let defaults = WelcomeStrings()
        let backOverride = WelcomeStrings(back: "Previous")
        let skipOverride = WelcomeStrings(skip: "Later")
        let continueOverride = WelcomeStrings(continue: "Next")
        let getStartedOverride = WelcomeStrings(getStarted: "Open Library")

        // Each override changes only its own title, leaving the others localized.
        XCTAssertEqual(titles(backOverride), ["Previous", defaults.skip, defaults.continue, defaults.getStarted])
        XCTAssertEqual(titles(skipOverride), [defaults.back, "Later", defaults.continue, defaults.getStarted])
        XCTAssertEqual(titles(continueOverride), [defaults.back, defaults.skip, "Next", defaults.getStarted])
        XCTAssertEqual(titles(getStartedOverride), [defaults.back, defaults.skip, defaults.continue, "Open Library"])
    }

    func testExplicitOverridesAreUsedWithoutTranslation() {
        let strings = WelcomeStrings(back: "Previous", skip: "Later", continue: "Next", getStarted: "Open Library")

        XCTAssertEqual(titles(strings), ["Previous", "Later", "Next", "Open Library"])
    }

    func testExplicitlyEmptyTitlesArePreserved() {
        let strings = WelcomeStrings(back: "", skip: "", continue: "", getStarted: "")

        XCTAssertEqual(titles(strings), ["", "", "", ""])
    }

    // MARK: - Helpers

    private func titles(_ strings: WelcomeStrings) -> [String] {
        [strings.back, strings.skip, strings.continue, strings.getStarted]
    }

    /// Expected copy also checks that each distributed table contains all four keys.
    private var expectedTranslations: [String: [String: String]] {
        [
            "en": ["Back": "Back", "Skip": "Skip", "Continue": "Continue", "Get Started": "Get Started"],
            "ja": ["Back": "戻る", "Skip": "スキップ", "Continue": "続ける", "Get Started": "はじめる"],
            "fr": ["Back": "Retour", "Skip": "Passer", "Continue": "Continuer", "Get Started": "Commencer"],
            "de": ["Back": "Zurück", "Skip": "Überspringen", "Continue": "Weiter", "Get Started": "Loslegen"],
            "es": ["Back": "Atrás", "Skip": "Omitir", "Continue": "Continuar", "Get Started": "Empezar"],
            "it": ["Back": "Indietro", "Skip": "Salta", "Continue": "Continua", "Get Started": "Inizia"],
            "pt-BR": ["Back": "Voltar", "Skip": "Pular", "Continue": "Continuar", "Get Started": "Começar"],
            "ko": ["Back": "뒤로", "Skip": "건너뛰기", "Continue": "계속", "Get Started": "시작하기"],
            "zh-Hans": ["Back": "返回", "Skip": "跳过", "Continue": "继续", "Get Started": "开始使用"],
            "zh-Hant": ["Back": "返回", "Skip": "略過", "Continue": "繼續", "Get Started": "開始使用"]
        ]
    }
}
