import Foundation

/// The settings' `UserDefaults` keys and defaults, shared by `@AppStorage` in the views and by the
/// model, which reads them directly.
enum Preferences {
    static let checkInterval = "checkIntervalHours"
    static let updatesHomebrew = "updatesHomebrewBeforeChecking"
    static let includesGreedyCasks = "includesGreedyCasks"
    static let notifies = "notifiesAboutUpdates"
    static let notifiesWhenInstallingStarts = "notifiesWhenAutomaticUpdatesStart"
    static let notifiesWhenInstallingEnds = "notifiesWhenAutomaticUpdatesEnd"
    static let installsAutomatically = "installsUpdatesAutomatically"
    static let announcedUpdates = "announcedUpdates"
    static let deselectedPackages = "deselectedPackages"

    /// Every kind of notification, each turned on and off on its own.
    static let notificationKinds = [notifies, notifiesWhenInstallingStarts, notifiesWhenInstallingEnds]

    static let checkIntervalOptions = [1, 3, 6, 12, 24]

    /// The same defaults as the `@AppStorage` declarations in `SettingsView`.
    static func register() {
        UserDefaults.standard.register(defaults: [
            checkInterval: 6,
            updatesHomebrew: true,
            includesGreedyCasks: false,
            notifies: true,
            notifiesWhenInstallingStarts: false,
            notifiesWhenInstallingEnds: true,
            installsAutomatically: false,
        ])
    }
}
