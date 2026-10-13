//
//  WelcomeLocalization.swift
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

/// Loads navigation copy from the resource bundle shipped with WelcomeKit.
/// The helper is ABI-visible so public default arguments can use it without exposing a new public API.
@usableFromInline
internal enum WelcomeLocalization {

    // MARK: - Resource Bundle

    /// The package's resources, independent of the host app's own string tables.
    /// CocoaPods embeds resources in a named bundle for both framework and static library integrations.
    static let bundle: Bundle? = {
        #if SWIFT_PACKAGE
        return Bundle.module
        #else
        // Dynamic frameworks may contain the bundle themselves. Static integrations copy it into the app.
        let containingBundle = Bundle(for: WelcomeLocalizationBundleToken.self)
        for candidate in [containingBundle, Bundle.main] {
            if let url = candidate.url(forResource: "WelcomeKitResources", withExtension: "bundle"),
               let resources = Bundle(url: url) {
                return resources
            }
        }

        // Keep navigation usable if the resource bundle was omitted when manually integrating the sources.
        return nil
        #endif
    }()

    // MARK: - String Lookup

    /// Resolves a title using the bundle's normal language selection and English development localization.
    /// - Parameters:
    ///   - key: The title's key in the WelcomeKit strings table.
    ///   - fallback: The English title to use if the bundle or key is unavailable.
    /// - Returns: The localized title, or the supplied fallback.
    @usableFromInline
    static func string(_ key: String, fallback: String) -> String {
        bundle?.localizedString(forKey: key, value: fallback, table: "WelcomeKit") ?? fallback
    }
}

#if !SWIFT_PACKAGE
/// Locates WelcomeKit's containing framework, or the app when CocoaPods links the library statically.
private final class WelcomeLocalizationBundleToken: NSObject {}
#endif
