import SwiftUI
import UserNotifications

@main
struct BrewpdateApp: App {
    @NSApplicationDelegateAdaptor private var delegate: AppDelegate
    @State private var model = AppModel()
    @State private var updater = Updater()

    init() {
        CrashReporter.start()
    }

    var body: some Scene {
        MenuBarExtra {
            MenuContentView()
                .environment(model)
        } label: {
            MenuBarLabel(count: model.upgradable.count, isUpdating: model.activity == .upgrading)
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

/// The icon in the menu bar: an empty mug, or a full one with update arrows in it, which turn while
/// updates are installed.
struct MenuBarLabel: View {
    let count: Int
    let isUpdating: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var frame = 0

    var body: some View {
        Group {
            if isUpdating {
                Image(nsImage: MenuBarIcon.updating[frame])
                    .accessibilityLabel(Text("Updating…"))
            } else if count > 0 {
                Image(nsImage: MenuBarIcon.updates)
                    .accessibilityLabel(Text("\(count) updates available"))
            } else {
                Image(nsImage: MenuBarIcon.empty)
                    .accessibilityLabel(Text("Brewpdate"))
            }
        }
        .task(id: isUpdating && !reduceMotion) {
            // Back to the start, which is the still icon, so it doesn't jump when the update ends.
            frame = 0
            guard isUpdating, !reduceMotion else { return }
            // Cancelled when the update ends: stops before turning on past the start again.
            while (try? await Task.sleep(for: MenuBarIcon.frameDuration)) != nil {
                frame = (frame + 1) % MenuBarIcon.updating.count
            }
        }
    }
}
