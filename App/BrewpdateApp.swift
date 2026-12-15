import SwiftUI
import UserNotifications

@main
struct BrewpdateApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model = AppModel()
    @State private var updater = Updater()

    var body: some Scene {
        MenuBarExtra {
            MenuContentView()
                .environment(model)
        } label: {
            MenuBarLabel(count: model.upgradable.count)
                #if DEBUG
                .task { await Screenshots.takeIfRequested(of: model) }
                #endif
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(model)
                .environment(updater)
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        UNUserNotificationCenter.current().delegate = self
    }

    /// Shows notifications while the app is active too, which a menu bar app is whenever its menu
    /// or settings are open.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list]
    }
}

/// The icon in the menu bar: an empty mug, or a full one with update arrows in it.
struct MenuBarLabel: View {
    let count: Int

    var body: some View {
        if count > 0 {
            Image(nsImage: MenuBarIcon.updates)
                .accessibilityLabel(Text("\(count) updates available"))
        } else {
            Image(nsImage: MenuBarIcon.empty)
                .accessibilityLabel(Text("Brewpdate"))
        }
    }
}
