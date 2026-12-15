#if DEBUG
import AppKit
import ScreenCaptureKit

/// Takes the screenshots for the README: opens the menu, saves a picture of each tab, and quits.
///
/// Only in a Debug build started with a folder in `BREWPDATE_SCREENSHOTS`, which is what
/// `Tools/screenshots` does. The app captures its own window because that needs no permission,
/// while a script would need both Accessibility and Screen Recording.
@MainActor
enum Screenshots {
    private struct Failure: Error, CustomStringConvertible {
        let description: String
    }

    private static let tabs: [(tab: MenuContentView.Tab, file: String)] = [
        (.updates, "brewpdate-update.png"),
        (.services, "brewpdate-services.png"),
    ]

    static func takeIfRequested(of model: AppModel) async {
        guard let path = ProcessInfo.processInfo.environment["BREWPDATE_SCREENSHOTS"] else { return }
        do {
            try await take(of: model, into: URL(filePath: path, directoryHint: .isDirectory))
            exit(EXIT_SUCCESS)
        } catch {
            FileHandle.standardError.write(Data("Error: \(error)\n".utf8))
            exit(EXIT_FAILURE)
        }
    }

    private static func take(of model: AppModel, into folder: URL) async throws {
        try await wait(for: "the list of updates") { model.lastChecked != nil && model.activity == .idle }

        // Always dark: captured without the desktop behind it, the light menu comes out a murky gray.
        NSApp.appearance = NSAppearance(named: .darkAqua)
        UserDefaults.standard.set(tabs[0].tab.rawValue, forKey: "selectedTab")
        let window = try await openMenu()
        // The menu loads the services when it opens.
        try await wait(for: "the list of services") { model.hasLoadedServices }
        if let problem = model.problem ?? model.servicesProblem {
            throw Failure(description: problem)
        }

        var size: CGSize?
        for (tab, file) in tabs {
            UserDefaults.standard.set(tab.rawValue, forKey: "selectedTab")
            try await settle(window)
            guard size == nil || size == window.frame.size else {
                throw Failure(description: "The tabs differ in size: \(size!) and \(window.frame.size).")
            }
            size = window.frame.size
            let url = folder.appending(path: file)
            try await capture(window).write(to: url)
            print(url.path(percentEncoded: false))
        }
    }

    /// Opens the menu as a click on its icon would and returns its window.
    private static func openMenu() async throws -> NSWindow {
        var button: NSStatusBarButton?
        try await wait(for: "the menu bar icon") {
            button = NSApp.windows.lazy.compactMap { $0.contentView.flatMap(statusBarButton) }.first
            return button != nil
        }
        let others = Set(NSApp.windows.map(ObjectIdentifier.init))
        try click(button!)

        var menu: NSWindow?
        try await wait(for: "the menu to open") {
            menu = NSApp.windows.first { $0.isVisible && $0.frame.height > 100 && !others.contains(ObjectIdentifier($0)) }
            return menu != nil
        }
        return menu!
    }

    private static func click(_ button: NSStatusBarButton) throws {
        // The button has no action. The menu bar tells the status item's delegate, which is
        // SwiftUI's, to show the menu, and a click made up by the app never gets there.
        // There is no public way from SwiftUI's menu to its status item, hence the key.
        guard #available(macOS 27.0, *), let window = button.window, window.responds(to: Selector(("statusItem"))),
              let item = window.value(forKey: "statusItem") as? NSStatusItem,
              let delegate = item.expandedInterfaceDelegate
        else {
            throw Failure(description: "The menu can't be opened. Taking screenshots needs macOS 27.")
        }
        delegate.statusItem(item, didBegin: NSStatusItemExpandedInterfaceSession())
    }

    private static func statusBarButton(in view: NSView) -> NSStatusBarButton? {
        view as? NSStatusBarButton ?? view.subviews.lazy.compactMap(statusBarButton).first
    }

    /// Waits until the window has kept its size for a second, as it changes with the tab, and
    /// animations are over.
    private static func settle(_ window: NSWindow) async throws {
        var size = window.frame.size
        var since = ContinuousClock.now
        try await wait(for: "the menu to settle") {
            if window.frame.size != size {
                size = window.frame.size
                since = .now
            }
            return since.duration(to: .now) > .seconds(1)
        }
    }

    private static func capture(_ window: NSWindow) async throws -> Data {
        guard window.isVisible else {
            throw Failure(description: "The menu was closed before its screenshot was taken.")
        }
        // Limited to the app's own windows, which is why this doesn't ask for Screen Recording.
        let content = try await SCShareableContent.currentProcess
        guard let shareable = content.windows.first(where: { $0.windowID == CGWindowID(window.windowNumber) }) else {
            throw Failure(description: "The menu's window can't be captured.")
        }
        let filter = SCContentFilter(desktopIndependentWindow: shareable)
        let configuration = SCStreamConfiguration()
        configuration.width = Int(filter.contentRect.width * CGFloat(filter.pointPixelScale))
        configuration.height = Int(filter.contentRect.height * CGFloat(filter.pointPixelScale))
        configuration.showsCursor = false
        configuration.ignoreShadowsSingleWindow = true
        configuration.captureResolution = .best

        let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: configuration)
        guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
            throw Failure(description: "The screenshot can't be saved as PNG.")
        }
        return png
    }

    private static func wait(for what: String, until condition: () -> Bool) async throws {
        let deadline = ContinuousClock.now + .seconds(15)
        while !condition() {
            guard .now < deadline else {
                throw Failure(description: "Timed out waiting for \(what).")
            }
            try await Task.sleep(for: .milliseconds(50))
        }
    }
}
#endif
