import AppKit
import BrewpdateKit
import Foundation
import Observation

/// Everything the menu shows: the outdated packages and which of them to upgrade, the services, and
/// what `brew` is doing right now.
@MainActor
@Observable
final class AppModel {
    enum Activity: Equatable {
        case idle
        case checking
        case upgrading
    }

    /// Nil when Homebrew isn't installed in one of its standard locations.
    private(set) var brew: Brew?
    private(set) var activity = Activity.idle
    private(set) var outdated: [OutdatedPackage] = []
    private(set) var lastChecked: Date?
    /// What went wrong last, for the user. Cleared by the next attempt.
    private(set) var problem: String?
    /// The output of the last upgrade.
    private(set) var log = ""

    private(set) var services: [BrewService] = []
    private(set) var hasLoadedServices = false
    private(set) var servicesProblem: String?
    /// The services with a start, stop or restart in progress.
    private(set) var busyServices: Set<String> = []

    /// Kept as the packages *not* to upgrade, so that new updates start out selected.
    private var deselected: Set<String> = []
    @ObservationIgnored private var lastAttempt: Date?
    @ObservationIgnored private var scheduler: Task<Void, Never>?
    @ObservationIgnored private let notifier = Notifier()
    @ObservationIgnored private let defaults = UserDefaults.standard

    init() {
        Preferences.register()
        locateBrew()
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            // A check that fell due during sleep runs right away, not at the end of a full interval.
            MainActor.assumeIsolated { self?.reschedule() }
        }
        Task {
            if defaults.bool(forKey: Preferences.notifies) {
                await notifier.requestAuthorization()
            }
        }
        reschedule()
    }

    func locateBrew() {
        var locations = Brew.defaultLocations
        #if DEBUG
        // A stand-in for `brew`, to try the menu with updates that aren't there; see the README.
        if let path = ProcessInfo.processInfo.environment["BREWPDATE_BREW"] {
            locations = [path]
        }
        #endif
        brew = Brew.locate(in: locations).map {
            Brew(
                executable: $0,
                askpass: Bundle.main.url(forResource: "askpass", withExtension: nil),
                // Read by `askpass`, which can't look up a translation on its own.
                additionalEnvironment: [
                    "BREWPDATE_ASKPASS_PROMPT": String(localized: "Homebrew needs your password to install an update."),
                ]
            )
        }
    }

    // MARK: - Selection

    /// The outdated packages `brew upgrade` will take, which leaves out pinned formulae.
    var upgradable: [OutdatedPackage] { outdated.filter { !$0.isPinned } }

    var selected: [OutdatedPackage] { upgradable.filter { !deselected.contains($0.id) } }

    func isSelected(_ package: OutdatedPackage) -> Bool {
        !package.isPinned && !deselected.contains(package.id)
    }

    func setSelected(_ package: OutdatedPackage, _ isSelected: Bool) {
        if isSelected {
            deselected.remove(package.id)
        } else {
            deselected.insert(package.id)
        }
    }

    // MARK: - Checking

    /// Restarts the schedule, for a changed interval or after sleep. Checks right away when a check
    /// is due.
    func reschedule() {
        scheduler?.cancel()
        scheduler = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                let hours = max(self.defaults.integer(forKey: Preferences.checkInterval), 1)
                let due = (self.lastAttempt ?? .distantPast).addingTimeInterval(TimeInterval(hours) * 3600)
                if due > .now {
                    // The continuous clock keeps counting while the Mac sleeps.
                    try? await Task.sleep(for: .seconds(due.timeIntervalSinceNow), clock: .continuous)
                    continue
                }
                await self.checkForUpdates()
                if (self.lastAttempt ?? .distantPast) < due {
                    // It didn't run: Homebrew is missing or busy with an upgrade. Retry in a bit.
                    try? await Task.sleep(for: .seconds(60))
                }
            }
        }
    }

    /// Runs `brew update`, if enabled, and then lists the outdated packages.
    func checkForUpdates() async {
        if brew == nil {
            // Installed since the last attempt, perhaps.
            locateBrew()
        }
        guard activity == .idle, let brew else { return }
        activity = .checking
        problem = nil
        lastAttempt = .now
        defer { activity = .idle }

        if defaults.bool(forKey: Preferences.updatesHomebrew) {
            do {
                try await brew.update()
            } catch {
                // Not fatal, the list is just as old as the last successful update. Offline, say.
                problem = describe(error)
            }
        }
        await loadOutdated(with: brew)
    }

    private func loadOutdated(with brew: Brew) async {
        do {
            let packages = try await brew.outdated(greedy: defaults.bool(forKey: Preferences.includesGreedyCasks))
            outdated = packages
            deselected.formIntersection(packages.map(\.id))
            lastChecked = .now
            if packages.isEmpty {
                notifier.withdraw()
            }
            await notifier.announce(packages)
        } catch {
            problem = describe(error)
        }
    }

    // MARK: - Upgrading

    /// Upgrades the selected packages, then lists what is still outdated.
    func upgradeSelected() async {
        let packages = selected
        guard activity == .idle, let brew, !packages.isEmpty else { return }
        activity = .upgrading
        problem = nil
        log = ""
        defer { activity = .idle }

        // The lines arrive off the main actor. A stream keeps them in order.
        let (lines, continuation) = AsyncStream.makeStream(of: String.self)
        let consumer = Task { @MainActor [weak self] in
            for await line in lines {
                self?.appendToLog(line)
            }
        }
        do {
            try await brew.upgrade(
                packages,
                greedy: defaults.bool(forKey: Preferences.includesGreedyCasks)
            ) { continuation.yield($0) }
        } catch {
            problem = describe(error)
        }
        continuation.finish()
        await consumer.value

        await loadOutdated(with: brew)
        // An upgrade restarts the services of upgraded formulae.
        await refreshServices()
    }

    private func appendToLog(_ line: String) {
        log += line + "\n"
        // Enough for any upgrade worth reading back; a huge text view would slow the menu down.
        let limit = 200_000
        if log.count > limit {
            log = "…\n" + log.suffix(limit / 2)
        }
    }

    // MARK: - Services

    func refreshServices() async {
        guard let brew else { return }
        do {
            services = try await brew.services()
            servicesProblem = nil
        } catch {
            servicesProblem = describe(error)
        }
        hasLoadedServices = true
    }

    func perform(_ action: BrewService.Action, on service: BrewService) async {
        guard let brew, !busyServices.contains(service.id) else { return }
        busyServices.insert(service.id)
        defer { busyServices.remove(service.id) }
        do {
            try await brew.perform(action, on: service.name)
            servicesProblem = nil
        } catch {
            servicesProblem = describe(error)
        }
        await refreshServices()
    }

    // MARK: - Errors

    private func describe(_ error: any Error) -> String {
        switch error as? BrewError {
        case .commandFailed(let arguments, let status, let message):
            let command = (["brew"] + arguments).joined(separator: " ")
            let summary = String(localized: "“\(command)” failed with exit code \(Int(status)).")
            return message.isEmpty ? summary : summary + "\n" + message
        case .unreadableOutput(let arguments):
            let command = (["brew"] + arguments).joined(separator: " ")
            return String(localized: "The output of “\(command)” couldn't be read.")
        case nil:
            return error.localizedDescription
        }
    }
}
