import UIKit
import XCTest
@testable import WelcomeKit

// MARK: - Shared Helpers

/// Builds pages and drives the hosted controller, shared by every UIKit test suite.
extension XCTestCase {

    @MainActor
    func topLeftRadius(of view: UIView) -> CGFloat {
        if #available(iOS 26.0, *) {
            return view.effectiveRadius(corner: .topLeft)
        }
        return view.layer.cornerRadius
    }

    @MainActor
    func informationPage(_ id: WelcomePage.ID, media: WelcomeMedia? = nil) -> WelcomePage {
        WelcomePage(id: id, title: .plain(id.rawValue), media: media)
    }

    @MainActor
    func optionsPage(_ id: WelcomePage.ID, choices: [WelcomeOption]) -> WelcomePage {
        WelcomePage(id: id, title: .plain(id.rawValue), options: choices)
    }


    /// Checks both direct tint consumers and colors derived from the tint for a visible option.
    @MainActor
    func assertAccent(_ expected: UIColor, for optionID: String,
                              in controller: WelcomeViewController,
                              file: StaticString = #filePath, line: UInt = #line) throws {
        // Find the primary button, the page indicator, and the option with its switch.
        let primary: UIButton = try find("welcome.primary", in: controller.view, file: file, line: line)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view, file: file, line: line)
        let option: UIControl = try find(optionID, in: controller.view, file: file, line: line)
        let optionSwitch = try XCTUnwrap(descendants(option).compactMap { $0 as? UISwitch }.first,
                                         file: file, line: line)
        let configuration = try XCTUnwrap(primary.configuration, file: file, line: line)

        // The controller and the primary button take the accent directly.
        XCTAssertEqual(controller.view.tintColor, expected, file: file, line: line)
        XCTAssertEqual(primary.tintColor, expected, file: file, line: line)

        // The primary button's fill is derived from its tint rather than set as a fixed color.
        XCTAssertNil(configuration.baseBackgroundColor, file: file, line: line)
        XCTAssertEqual(configuration.background.resolvedBackgroundColor(for: primary.tintColor)
            .resolvedColor(with: primary.traitCollection), expected.resolvedColor(with: primary.traitCollection),
                       file: file, line: line)

        // The page indicator follows the title color rather than the accent.
        XCTAssertEqual(progress.currentPageIndicatorTintColor, WelcomeAppearance().titleColor, file: file, line: line)

        // The option and its switch use the accent, while the row keeps the secondary background.
        XCTAssertEqual(option.tintColor, expected, file: file, line: line)
        XCTAssertEqual(optionSwitch.onTintColor, expected, file: file, line: line)
        XCTAssertEqual(optionSwitch.isOn, option.isSelected, file: file, line: line)
        XCTAssertEqual(option.backgroundColor, WelcomeAppearance().secondaryBackgroundColor, file: file, line: line)
    }

    /// Checks that the current page fills the controller while its heading sits clear of the
    /// navigation controls, the footer, and the horizontal safe area.
    @MainActor
    func assertPageContentClearsControls(_ pageID: WelcomePage.ID, in controller: WelcomeViewController,
                                                 file: StaticString = #filePath, line: UInt = #line) throws {
        // Find the pages, the controls around them, and the current page's heading.
        let collection: WelcomePagingView = try find("welcome.pages", in: controller.view, file: file, line: line)
        let back = try navigationButton("welcome.back", in: controller, file: file, line: line)
        let skip = try navigationButton("welcome.skip", in: controller, file: file, line: line)
        let progress: UIPageControl = try find("welcome.progress", in: controller.view, file: file, line: line)
        let heading: UIView = try find("welcome.title.\(pageID.rawValue)", in: controller.view,
                                        file: file, line: line)

        // Compare everything in the controller's coordinate space.
        let safeBounds = controller.view.bounds.inset(by: controller.view.safeAreaInsets)
        let headingFrame = heading.convert(heading.bounds, to: controller.view)

        // The pages fill the controller, and the visible heading sits between the top row and the footer.
        XCTAssertEqual(collection.frame, controller.view.bounds, file: file, line: line)
        XCTAssertGreaterThan(headingFrame.height, 0, file: file, line: line)
        XCTAssertGreaterThanOrEqual(headingFrame.minY, max(back.frame.maxY, skip.frame.maxY), file: file, line: line)
        XCTAssertLessThanOrEqual(headingFrame.maxY, progress.convert(progress.bounds, to: controller.view).minY,
                                 file: file, line: line)

        // The heading also stays within the horizontal safe area.
        XCTAssertGreaterThanOrEqual(headingFrame.minX, safeBounds.minX, file: file, line: line)
        XCTAssertLessThanOrEqual(headingFrame.maxX, safeBounds.maxX, file: file, line: line)
    }

    /// Applies a host-selected text size without changing the simulator's global settings.
    @MainActor
    func setContentSizeCategory(_ category: UIContentSizeCategory,
                                        on controller: UIViewController, in host: ViewHost) {
        if #available(iOS 17.0, *) {
            controller.traitOverrides.preferredContentSizeCategory = category
            controller.updateTraitsIfNeeded()
            for view in descendants(controller.view) {
                view.updateTraitsIfNeeded()
            }
        } else {
            host.container.setOverrideTraitCollection(UITraitCollection(preferredContentSizeCategory: category),
                                                      forChild: controller)
        }
    }

    @MainActor
    func find<T: UIView>(_ identifier: String, in root: UIView,
                                file: StaticString = #filePath, line: UInt = #line) throws -> T {
        try XCTUnwrap(descendants(root).first { $0.accessibilityIdentifier == identifier } as? T,
                      "Missing \(identifier)", file: file, line: line)
    }

    @MainActor
    func descendants(_ root: UIView) -> [UIView] {
        [root] + root.subviews.flatMap { descendants($0) }
    }

    /// Finds Back or Skip, which fade with the pages' scroll position.
    @MainActor
    func navigationButton(_ identifier: String, in controller: WelcomeViewController,
                                  file: StaticString = #filePath, line: UInt = #line) throws -> UIButton {
        try find(identifier, in: controller.view, file: file, line: line)
    }

    /// Whether Back or Skip is fully shown, rather than hidden or partway through a fade.
    @MainActor
    func isShown(_ button: UIButton) -> Bool {
        !button.isHidden && button.alpha > 0.99
    }

    @MainActor
    func tap(_ identifier: String, in controller: WelcomeViewController,
                     file: StaticString = #filePath, line: UInt = #line) throws {
        let control: UIControl = try find(identifier, in: controller.view, file: file, line: line)
        control.sendActions(for: .touchUpInside)
        layout(controller)
    }

    @MainActor
    func appear(_ controller: UIViewController) {
        controller.beginAppearanceTransition(true, animated: false)
        controller.endAppearanceTransition()
    }

    @MainActor
    func disappear(_ controller: UIViewController) {
        controller.beginAppearanceTransition(false, animated: false)
        controller.endAppearanceTransition()
    }

    /// Gives the controller a vertical size class, as a phone in landscape has, and lays it out.
    @MainActor
    func setVerticalSizeClass(_ sizeClass: UIUserInterfaceSizeClass, on controller: UIViewController,
                                      in host: ViewHost) {
        if #available(iOS 17.0, *) {
            controller.traitOverrides.verticalSizeClass = sizeClass
            controller.updateTraitsIfNeeded()
            for view in descendants(controller.view) {
                view.updateTraitsIfNeeded()
            }
        } else {
            host.container.setOverrideTraitCollection(UITraitCollection(verticalSizeClass: sizeClass),
                                                      forChild: controller)
        }
        layout(controller)
    }

    @MainActor
    func layout(_ controller: UIViewController) {
        // Lay out the controller, then the paging scroll view inside it.
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
        for pages in descendants(controller.view) where pages.accessibilityIdentifier == "welcome.pages" {
            pages.layoutIfNeeded()
        }

        // Width-dependent media heights are updated during the first layout pass.
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
    }
}

// MARK: - Delegate Fixtures

/// Records every outcome reported to the delegate, standing in for a host.
@MainActor
final class OutcomeRecorder: WelcomeViewControllerDelegate {

    private(set) var outcomes: [WelcomeOutcome] = []

    func welcomeViewController(_ controller: WelcomeViewController, didFinishWith outcome: WelcomeOutcome) {
        outcomes.append(outcome)
    }
}

// MARK: - Media Fixtures

/// Records overlap queries for artwork that leaves its leading corner empty.
@MainActor
final class ShapeMediaView: UIView, WelcomeMediaView {

    private(set) var intersectionQueries: [CGRect] = []

    var occupiedBounds: CGRect {
        CGRect(x: 80, y: 0, width: max(0, bounds.width - 80), height: bounds.height)
    }

    func preferredSize(fitting size: CGSize, placement: WelcomeMediaPlacement) -> CGSize {
        CGSize(width: size.width, height: 100)
    }

    func contentIntersects(_ rect: CGRect) -> Bool {
        intersectionQueries.append(rect)
        return occupiedBounds.intersects(rect)
    }
}

/// Records lifecycle calls and measured widths, standing in for a host's custom media view.
@MainActor
final class LifecycleMediaView: UIView, WelcomeMediaView {

    var onActive: () -> Void = {}
    var onInactive: () -> Void = {}
    var height: (CGFloat) -> CGFloat = { _ in 120 }
    private(set) var isActive = false
    private(set) var measuredWidths: [CGFloat] = []

    /// The width to report above the text, or `nil` for the default of the full width.
    var width: ((CGFloat) -> CGFloat)?

    /// The size to report beside the text, or `nil` for the default of the full width.
    var size: ((CGSize) -> CGSize)?

    func preferredSize(fitting size: CGSize, placement: WelcomeMediaPlacement) -> CGSize {
        // Report a custom size beside the text, or measure the height at the chosen width.
        if placement == .besideText, let custom = self.size?(size) {
            return custom
        }
        let width = placement == .aboveText ? self.width?(size.width) ?? size.width : size.width
        measuredWidths.append(width)
        return CGSize(width: width, height: height(width))
    }

    func didBecomeActive() {
        isActive = true
        onActive()
    }

    func didResignActive() {
        isActive = false
        onInactive()
    }
}

/// Sizes its wrapped label before receiving a frame, relying on WelcomeKit's default measurement.
@MainActor
final class FittingMediaView: UIView, WelcomeMediaView {

    let label = UILabel()

    init() {
        super.init(frame: .zero)

        label.text = "Custom media measures its own content."
        label.font = .systemFont(ofSize: 17)
        label.numberOfLines = 0
        addSubview(label)
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func sizeThatFits(_ size: CGSize) -> CGSize {
        let availableWidth = max(0, size.width - 32)
        let labelSize = label.sizeThatFits(CGSize(width: availableWidth, height: .greatestFiniteMagnitude))
        return CGSize(width: size.width, height: ceil(labelSize.height) + 32)
    }

    override func layoutSubviews() {
        super.layoutSubviews()

        label.frame = bounds.insetBy(dx: 16, dy: 16)
    }
}

// MARK: - Visible Modal Test Host

/// A real, visible UIKit presentation keeps page animations asynchronous
/// and provides complete appearance transitions without timers or run-loop sleeps.
@MainActor
final class ModalHost {

    let window: UIWindow
    let presenter = ModalHostViewController()

    /// Restores the application's key window after the temporary presentation ends.
    private weak var previousKeyWindow: UIWindow?

    init() throws {
        let windowScene = try XCTUnwrap(
            UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first,
            "The example must connect a window scene before modal presentation tests can run."
        )
        previousKeyWindow = windowScene.windows.first { $0.isKeyWindow }
        window = UIWindow(windowScene: windowScene)
        window.rootViewController = presenter
    }

    /// Presents the controller with its own presentation: a sheet where the window's width is
    /// regular, and covering the screen where it's compact.
    func present(_ controller: UIViewController, animated: Bool = false) async {
        // Show the window first, waiting until its presenter has fully appeared.
        if window.isHidden {
            await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
                presenter.onNextAppearance = { continuation.resume() }
                window.makeKeyAndVisible()
            }
        }

        // Present the controller, waiting until UIKit reports the presentation complete.
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            presenter.present(controller, animated: animated) { continuation.resume() }
        }
    }

    func dismiss(animated: Bool = false) async {
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            presenter.dismiss(animated: animated) { continuation.resume() }
        }
    }

    func close() {
        // Hide the temporary window and release its presenter.
        let shouldRestoreKeyWindow = window.isKeyWindow
        window.isHidden = true
        window.rootViewController = nil

        // Return key status to the window that held it before the test.
        if shouldRestoreKeyWindow, let previousKeyWindow, !previousKeyWindow.isHidden {
            previousKeyWindow.makeKey()
        }
    }
}

@MainActor
final class ModalHostViewController: UIViewController {

    /// Resumes the waiting test only after UIKit finishes the presenter's appearance transition.
    var onNextAppearance: (() -> Void)?

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)

        let callback = onNextAppearance
        onNextAppearance = nil
        callback?()
    }
}

// MARK: - Containment Test Host

/// Lays out a child controller in a hidden window so tests can drive appearance and scrolling explicitly.
@MainActor
final class ViewHost {

    let window: UIWindow
    let container = UIViewController()
    let controller: UIViewController

    init(_ controller: UIViewController, size: CGSize = CGSize(width: 390, height: 844),
         tintColor: UIColor? = nil, attachesToWindow: Bool = false) {
        // Build a window of the requested size around a plain container controller.
        self.controller = controller
        window = UIWindow(frame: CGRect(origin: .zero, size: size))
        window.tintColor = tintColor
        window.rootViewController = container

        // Complete containment without showing the window or starting automatic appearance transitions.
        container.loadViewIfNeeded()
        container.view.frame = window.bounds
        if (tintColor != nil || attachesToWindow) && container.view.superview == nil {
            // A hidden root controller is not always installed automatically. Tint and trait
            // propagation require a real window hierarchy while preserving synchronous page navigation.
            window.addSubview(container.view)
        }

        // Model a phone in portrait whatever the simulator's orientation, since the window would
        // otherwise take its size classes from the screen. Tests override these as they need.
        if #available(iOS 17.0, *) {
            container.traitOverrides.horizontalSizeClass = .compact
            container.traitOverrides.verticalSizeClass = .regular
        }

        // Add the controller as a child, filling the container.
        container.addChild(controller)
        controller.loadViewIfNeeded()
        container.view.addSubview(controller.view)
        controller.view.frame = container.view.bounds
        controller.didMove(toParent: container)

        // Resolve the container first, then the page's width-dependent media layout.
        container.view.setNeedsLayout()
        container.view.layoutIfNeeded()
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()
    }

    func close() {
        controller.willMove(toParent: nil)
        controller.view.removeFromSuperview()
        controller.removeFromParent()
        window.rootViewController = nil
    }
}

// MARK: - Media

extension WelcomeMedia {

    /// Creates the media's view with the default appearance, for tests that don't depend on colors.
    @MainActor
    func makeView() -> any WelcomeMediaView {
        makeView(appearance: WelcomeAppearance())
    }
}
