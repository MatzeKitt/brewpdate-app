import Foundation

/// A formula's background service, as `brew services list --json` reports it.
public struct BrewService: Identifiable, Hashable, Sendable, Decodable {
    public enum Status: Hashable, Sendable {
        case started
        case stopped
        /// Installed but never started, or stopped and unregistered.
        case none
        /// Registered, but exited with a non-zero status.
        case error
        /// Registered to run at an interval or on demand, and not running right now.
        case scheduled
        /// Anything newer Homebrew reports, like `unknown` or `other`.
        case other(String)

        init(rawValue: String) {
            switch rawValue {
            case "started": self = .started
            case "stopped": self = .stopped
            case "none": self = .none
            case "error": self = .error
            case "scheduled": self = .scheduled
            default: self = .other(rawValue)
            }
        }

        /// Whether a stop and a restart make sense, rather than a start.
        public var isActive: Bool {
            switch self {
            case .started, .scheduled, .error: true
            case .stopped, .none, .other: false
            }
        }
    }

    public enum Action: String, Sendable, CaseIterable {
        case start
        case stop
        case restart
    }

    public let name: String
    public let status: Status
    /// The user the service runs as. `root` for a service started with `sudo brew services`.
    public let user: String?
    public let exitCode: Int?

    public var id: String { name }

    public init(name: String, status: Status, user: String? = nil, exitCode: Int? = nil) {
        self.name = name
        self.status = status
        self.user = user
        self.exitCode = exitCode
    }

    enum CodingKeys: String, CodingKey {
        case name, status, user
        case exitCode = "exit_code"
    }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        name = try container.decode(String.self, forKey: .name)
        status = Status(rawValue: try container.decodeIfPresent(String.self, forKey: .status) ?? "")
        user = try container.decodeIfPresent(String.self, forKey: .user)
        exitCode = try container.decodeIfPresent(Int.self, forKey: .exitCode)
    }

    /// Reads the output of `brew services list --json`, sorted by name.
    public static func decodeList(from data: Data) throws -> [BrewService] {
        // Homebrew prints nothing at all, not `[]`, when no installed formula has a service.
        guard data.contains(where: { !Character(UnicodeScalar($0)).isWhitespace }) else { return [] }
        return try JSONDecoder().decode([BrewService].self, from: data).sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }
}
