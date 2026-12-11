import Foundation

/// A failed `brew` command.
public enum BrewError: Error, Equatable, Sendable {
    /// `brew` exited with a non-zero status. `message` is what it reported as the cause.
    case commandFailed(arguments: [String], status: Int32, message: String)
    /// `brew` printed something that isn't the JSON it was asked for.
    case unreadableOutput(arguments: [String])
}

/// Runs the Homebrew command line tool.
///
/// An app launched from the Finder inherits almost no environment: no `PATH` beyond the system's,
/// and nothing from the user's shell profile. Every command therefore runs with a `PATH` that leads
/// to Homebrew's own tools first, and with Homebrew's automatic update turned off, as checks run
/// `brew update` on their own.
public struct Brew: Sendable {
    /// Apple silicon first, then Intel.
    public static let defaultLocations = ["/opt/homebrew/bin/brew", "/usr/local/bin/brew"]

    public let executable: URL
    /// A program that asks for the user's password, for casks whose installer needs `sudo`.
    /// Without one, `sudo` has no terminal to ask on and these upgrades fail.
    public var askpass: URL?
    /// Set for every command, after and above everything else.
    public var additionalEnvironment: [String: String]

    public init(executable: URL, askpass: URL? = nil, additionalEnvironment: [String: String] = [:]) {
        self.executable = executable
        self.askpass = askpass
        self.additionalEnvironment = additionalEnvironment
    }

    /// Finds `brew` in one of its standard locations.
    public static func locate(
        in locations: [String] = defaultLocations,
        isExecutable: (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }
    ) -> URL? {
        locations.first(where: isExecutable).map { URL(filePath: $0) }
    }

    var environment: [String: String] {
        var environment = ProcessInfo.processInfo.environment
        // String paths rather than URLs: a directory URL's path keeps its trailing slash.
        let bin = (executable.path(percentEncoded: false) as NSString).deletingLastPathComponent
        let prefix = (bin as NSString).deletingLastPathComponent
        environment["PATH"] = [
            bin, (prefix as NSString).appendingPathComponent("sbin"),
            "/usr/bin", "/bin", "/usr/sbin", "/sbin",
        ].joined(separator: ":")
        environment["HOMEBREW_NO_AUTO_UPDATE"] = "1"
        environment["HOMEBREW_NO_ENV_HINTS"] = "1"
        environment["HOMEBREW_NO_COLOR"] = "1"
        // Homebrew runs `sudo -A` when this is set, so the password is asked for in a dialog.
        if let askpass {
            environment["SUDO_ASKPASS"] = askpass.path(percentEncoded: false)
        }
        environment.merge(additionalEnvironment) { _, new in new }
        return environment
    }

    // MARK: - Updates

    /// Fetches the newest formulae and casks, `brew update`.
    public func update() async throws {
        try await execute(["update"])
    }

    /// Lists the installed formulae and casks with a newer version.
    ///
    /// - Parameter greedy: Also lists casks that update themselves or are versioned `latest`.
    public func outdated(greedy: Bool) async throws -> [OutdatedPackage] {
        var arguments = ["outdated", "--json=v2"]
        if greedy {
            arguments.append("--greedy")
        }
        // Not checked by `execute`: `brew outdated` may exit with an error status while still
        // printing its list, and the list is what counts.
        let result = try await run(arguments)
        do {
            return try OutdatedPackage.decodeList(from: result.output)
        } catch {
            if result.status != 0 {
                throw Self.failure(of: arguments, result)
            }
            throw BrewError.unreadableOutput(arguments: arguments)
        }
    }

    /// The commands that upgrade `packages`: one for the formulae and one for the casks, as a name
    /// may belong to both. Pinned formulae are left out, `brew upgrade` would refuse them.
    public static func upgradeCommands(for packages: [OutdatedPackage], greedy: Bool) -> [[String]] {
        let upgradable = packages.filter { !$0.isPinned }
        let formulae = upgradable.filter { $0.kind == .formula }.map(\.name)
        let casks = upgradable.filter { $0.kind == .cask }.map(\.name)
        var commands: [[String]] = []
        if !formulae.isEmpty {
            commands.append(["upgrade", "--formula"] + formulae)
        }
        if !casks.isEmpty {
            commands.append(["upgrade", "--cask"] + (greedy ? ["--greedy"] : []) + casks)
        }
        return commands
    }

    /// Upgrades `packages`, reporting the output line by line.
    ///
    /// The casks are upgraded even when the formulae failed. The first failure is thrown at the end.
    public func upgrade(
        _ packages: [OutdatedPackage],
        greedy: Bool,
        onLine: @escaping @Sendable (String) -> Void
    ) async throws {
        var firstFailure: (any Error)?
        for command in Self.upgradeCommands(for: packages, greedy: greedy) {
            onLine("==> brew \(command.joined(separator: " "))")
            do {
                try await execute(command, onLine: onLine)
            } catch {
                firstFailure = firstFailure ?? error
            }
        }
        if let firstFailure {
            throw firstFailure
        }
    }

    // MARK: - Services

    /// Lists the services of all installed formulae, running or not.
    public func services() async throws -> [BrewService] {
        let arguments = ["services", "list", "--json"]
        let result = try await execute(arguments)
        do {
            return try BrewService.decodeList(from: result.output)
        } catch {
            throw BrewError.unreadableOutput(arguments: arguments)
        }
    }

    /// Starts, stops or restarts a service.
    public func perform(_ action: BrewService.Action, on service: String) async throws {
        try await execute(["services", action.rawValue, service])
    }

    // MARK: - Running

    private func run(_ arguments: [String], onLine: (@Sendable (String) -> Void)? = nil) async throws -> CommandResult {
        try await CommandRunner.run(executable, arguments: arguments, environment: environment, onLine: onLine)
    }

    @discardableResult
    private func execute(_ arguments: [String], onLine: (@Sendable (String) -> Void)? = nil) async throws -> CommandResult {
        let result = try await run(arguments, onLine: onLine)
        guard result.status == 0 else {
            throw Self.failure(of: arguments, result)
        }
        return result
    }

    static func failure(of arguments: [String], _ result: CommandResult) -> BrewError {
        BrewError.commandFailed(
            arguments: arguments,
            status: result.status,
            message: errorMessage(in: result.errorText.isEmpty ? result.outputText : result.errorText)
        )
    }

    /// The part of `brew`'s output that explains a failure: its `Error:` lines, or else the last
    /// few lines it printed.
    static func errorMessage(in output: String) -> String {
        let lines = output.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        let errors = lines.filter { $0.hasPrefix("Error:") }
        return (errors.isEmpty ? Array(lines.suffix(3)) : errors).joined(separator: "\n")
    }
}
