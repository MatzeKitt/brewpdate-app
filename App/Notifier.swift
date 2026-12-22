import BrewpdateKit
import Foundation
import UserNotifications

/// Tells the user about new updates, once per package and version, and about updates being
/// installed automatically. Each kind of notification can be turned off in the settings.
@MainActor
final class Notifier {
    private let center = UNUserNotificationCenter.current()
    private let defaults = UserDefaults.standard

    private enum Identifier {
        static let available = "updates"
        /// Shared by the start and the end of an automatic update, so that the end replaces the
        /// start.
        static let automatic = "installed"
    }

    func requestAuthorization() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    /// Announces the packages that weren't announced in this version before.
    ///
    /// The announced versions are kept across launches, so a relaunch doesn't announce the same
    /// updates again. Packages no longer outdated are forgotten.
    ///
    /// - Parameter installing: The packages about to be installed automatically. They count as
    ///   announced, as the user hears about them once they are installed.
    func announce(_ packages: [OutdatedPackage], except installing: Set<String> = []) async {
        let keys = Set(packages.map { "\($0.id)@\($0.currentVersion)" })
        let announced = Set(defaults.stringArray(forKey: Preferences.announcedUpdates) ?? [])
        defaults.set(Array(keys), forKey: Preferences.announcedUpdates)

        let available = packages.filter { !installing.contains($0.id) }
        let new = available.filter { !announced.contains("\($0.id)@\($0.currentVersion)") }
        guard !new.isEmpty else { return }
        await deliver(
            title: String(localized: "\(available.count) updates available"),
            body: new.map(\.name).formatted(.list(type: .and)),
            identifier: Identifier.available,
            if: Preferences.notifies
        )
    }

    /// Tells the user that an automatic update starts installing the packages.
    func announceInstalling(_ packages: [OutdatedPackage]) async {
        await deliver(
            title: String(localized: "Installing \(packages.count) updates"),
            body: packages.map(\.name).formatted(.list(type: .and)),
            identifier: Identifier.automatic,
            if: Preferences.notifiesWhenInstallingStarts
        )
    }

    /// Tells the user what an automatic update installed, and what it didn't. In place of the
    /// notification that it started, which goes either way, as it's over.
    func announceInstalled(_ installed: [OutdatedPackage], failed: [OutdatedPackage]) async {
        let failedNames = failed.map(\.name).formatted(.list(type: .and))
        let title: String
        var lines: [String] = []
        if installed.isEmpty {
            guard !failed.isEmpty else {
                center.removeDeliveredNotifications(withIdentifiers: [Identifier.automatic])
                return
            }
            title = String(localized: "\(failed.count) updates couldn't be installed")
            lines.append(failedNames)
        } else {
            title = String(localized: "\(installed.count) updates installed")
            lines.append(installed.map(\.name).formatted(.list(type: .and)))
            if !failed.isEmpty {
                lines.append(String(localized: "Not installed: \(failedNames)"))
            }
        }
        center.removeDeliveredNotifications(withIdentifiers: [Identifier.automatic])
        await deliver(
            title: title,
            body: lines.joined(separator: "\n"),
            identifier: Identifier.automatic,
            if: Preferences.notifiesWhenInstallingEnds
        )
    }

    func withdraw() {
        center.removeDeliveredNotifications(withIdentifiers: [Identifier.available])
    }

    /// Shows a notification, if the user wants this kind. A new one replaces the last one with the
    /// same identifier.
    ///
    /// - Parameter preference: The setting that turns this kind of notification on.
    private func deliver(title: String, body: String, identifier: String, if preference: String) async {
        guard defaults.bool(forKey: preference) else { return }
        guard await center.notificationSettings().authorizationStatus == .authorized else { return }

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: nil)
        try? await center.add(request)
    }
}
