import BrewpdateKit
import Foundation
import UserNotifications

/// Tells the user about new updates, once per package and version.
@MainActor
final class Notifier {
    private let center = UNUserNotificationCenter.current()
    private let defaults = UserDefaults.standard

    func requestAuthorization() async {
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
    }

    /// Announces the packages that weren't announced in this version before.
    ///
    /// The announced versions are kept across launches, so a relaunch doesn't announce the same
    /// updates again. Packages no longer outdated are forgotten.
    func announce(_ packages: [OutdatedPackage]) async {
        let keys = Set(packages.map { "\($0.id)@\($0.currentVersion)" })
        let announced = Set(defaults.stringArray(forKey: Preferences.announcedUpdates) ?? [])
        defaults.set(Array(keys), forKey: Preferences.announcedUpdates)

        let new = packages.filter { !announced.contains("\($0.id)@\($0.currentVersion)") }
        guard !new.isEmpty, defaults.bool(forKey: Preferences.notifies) else { return }
        guard await center.notificationSettings().authorizationStatus == .authorized else { return }

        let content = UNMutableNotificationContent()
        content.title = String(localized: "\(packages.count) updates available")
        content.body = new.map(\.name).formatted(.list(type: .and))
        // One notification at a time: a new one replaces the last.
        let request = UNNotificationRequest(identifier: "updates", content: content, trigger: nil)
        try? await center.add(request)
    }

    func withdraw() {
        center.removeDeliveredNotifications(withIdentifiers: ["updates"])
    }
}
