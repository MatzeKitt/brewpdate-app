import ServiceManagement
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(Updater.self) private var updater

    @AppStorage(Preferences.checkInterval) private var checkInterval = 6
    @AppStorage(Preferences.updatesHomebrew) private var updatesHomebrew = true
    @AppStorage(Preferences.includesGreedyCasks) private var includesGreedyCasks = false
    @AppStorage(Preferences.notifies) private var notifies = true
    @AppStorage(Preferences.installsAutomatically) private var installsAutomatically = false
    @AppStorage(Preferences.notifiesWhenInstallingStarts) private var notifiesWhenInstallingStarts = false
    @AppStorage(Preferences.notifiesWhenInstallingEnds) private var notifiesWhenInstallingEnds = true
    @AppStorage(CrashReporter.enabledKey) private var sendsCrashReports = true

    @State private var launchesAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginItemProblem: String?

    var body: some View {
        @Bindable var updater = updater

        Form {
            Section {
                Toggle("Open at login", isOn: $launchesAtLogin)
                    .onChange(of: launchesAtLogin) { _, enabled in
                        setLaunchesAtLogin(enabled)
                    }
                if let loginItemProblem {
                    Text(verbatim: loginItemProblem)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section("Homebrew") {
                Picker("Check for updates", selection: $checkInterval) {
                    ForEach(Preferences.checkIntervalOptions, id: \.self) { hours in
                        Text("Every \(hours) hours").tag(hours)
                    }
                }
                .onChange(of: checkInterval) {
                    model.reschedule()
                }
                Toggle(isOn: $updatesHomebrew) {
                    Text("Update Homebrew before checking")
                    Text("Runs “brew update” to fetch the newest versions first. Without it, only versions Homebrew already knows about are found.")
                }
                Toggle(isOn: $includesGreedyCasks) {
                    Text("Include casks that update themselves")
                    Text("Apps like browsers usually install their own updates. With this, Homebrew updates them as well.")
                }
                .onChange(of: includesGreedyCasks) {
                    Task { await model.checkForUpdates() }
                }
                Toggle(isOn: $installsAutomatically) {
                    Text("Install updates automatically")
                    Text("Installs the checked updates after each check, starting now. Uncheck an update in the menu to leave it out.")
                }
                .onChange(of: installsAutomatically) { _, enabled in
                    if enabled {
                        Task { await model.checkForUpdates() }
                    }
                }
            }

            Section("Notifications") {
                Toggle("About new updates", isOn: $notifies)
                    .onChange(of: notifies, requestAuthorization)
                Toggle("When automatic updates start", isOn: $notifiesWhenInstallingStarts)
                    .onChange(of: notifiesWhenInstallingStarts, requestAuthorization)
                    .disabled(!installsAutomatically)
                Toggle(isOn: $notifiesWhenInstallingEnds) {
                    Text("When automatic updates finish")
                    Text("Lists what was installed and what wasn't.")
                }
                .onChange(of: notifiesWhenInstallingEnds, requestAuthorization)
                .disabled(!installsAutomatically)
            }

            Section("Brewpdate \(updater.version)") {
                Toggle("Check for new versions automatically", isOn: $updater.automaticallyChecksForUpdates)
                Toggle("Install new versions automatically", isOn: $updater.automaticallyDownloadsUpdates)
                    .disabled(!updater.automaticallyChecksForUpdates)
                LabeledContent {
                    Button("Check Now") { updater.checkForUpdates() }
                        .disabled(!updater.canCheckForUpdates)
                } label: {
                    Text("Brewpdate updates itself with Sparkle.")
                        .foregroundStyle(.secondary)
                }
                Toggle(isOn: $sendsCrashReports) {
                    Text("Send crash reports")
                    Text("When the app crashes, the developer gets a report with technical details, like the place in the code, the app's version and the device model.")
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 460)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Asks for the permission to notify, which macOS asks the user only the first time.
    private func requestAuthorization(_ wasEnabled: Bool, _ isEnabled: Bool) {
        if isEnabled {
            Task { await Notifier().requestAuthorization() }
        }
    }

    private func setLaunchesAtLogin(_ enabled: Bool) {
        let service = SMAppService.mainApp
        guard enabled != (service.status == .enabled) else { return }
        do {
            if enabled {
                try service.register()
            } else {
                try service.unregister()
            }
            loginItemProblem = nil
        } catch {
            loginItemProblem = error.localizedDescription
        }
        // Registering may still need the user's approval in System Settings.
        launchesAtLogin = service.status == .enabled
        if service.status == .requiresApproval {
            SMAppService.openSystemSettingsLoginItems()
        }
    }
}
