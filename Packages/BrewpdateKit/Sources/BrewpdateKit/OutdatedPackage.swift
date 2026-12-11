import Foundation

/// A formula or cask with a newer version than the one installed, as `brew outdated` reports it.
public struct OutdatedPackage: Identifiable, Hashable, Sendable {
    public enum Kind: String, Hashable, Sendable {
        case formula
        case cask
    }

    public let name: String
    public let kind: Kind
    /// Usually one. A formula keeps several when old versions weren't cleaned up yet.
    public let installedVersions: [String]
    public let currentVersion: String
    /// A pinned formula is listed by `brew outdated` but skipped by `brew upgrade`.
    public let isPinned: Bool

    /// Unique across both kinds: a formula and a cask may share a name, like `docker`.
    public var id: String { "\(kind.rawValue):\(name)" }

    public var installedVersion: String { installedVersions.last ?? "" }

    public init(name: String, kind: Kind, installedVersions: [String], currentVersion: String, isPinned: Bool = false) {
        self.name = name
        self.kind = kind
        self.installedVersions = installedVersions
        self.currentVersion = currentVersion
        self.isPinned = isPinned
    }
}

extension OutdatedPackage {
    /// Reads the output of `brew outdated --json=v2`, formulae and casks together, sorted by name.
    public static func decodeList(from data: Data) throws -> [OutdatedPackage] {
        let response = try JSONDecoder().decode(Response.self, from: data)
        let formulae = response.formulae.map {
            OutdatedPackage(
                name: $0.name,
                kind: .formula,
                installedVersions: $0.installedVersions,
                currentVersion: $0.currentVersion,
                isPinned: $0.pinned ?? false
            )
        }
        let casks = response.casks.map {
            OutdatedPackage(
                name: $0.name,
                kind: .cask,
                installedVersions: $0.installedVersions.values,
                currentVersion: $0.currentVersion
            )
        }
        return (formulae + casks).sorted {
            $0.name.localizedStandardCompare($1.name) == .orderedAscending
        }
    }

    private struct Response: Decodable {
        var formulae: [Formula] = []
        var casks: [Cask] = []

        enum CodingKeys: CodingKey {
            case formulae, casks
        }

        init(from decoder: any Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            formulae = try container.decodeIfPresent([Formula].self, forKey: .formulae) ?? []
            casks = try container.decodeIfPresent([Cask].self, forKey: .casks) ?? []
        }
    }

    private struct Formula: Decodable {
        let name: String
        let installedVersions: [String]
        let currentVersion: String
        let pinned: Bool?

        enum CodingKeys: String, CodingKey {
            case name, pinned
            case installedVersions = "installed_versions"
            case currentVersion = "current_version"
        }
    }

    private struct Cask: Decodable {
        let name: String
        let installedVersions: Versions
        let currentVersion: String

        enum CodingKeys: String, CodingKey {
            case name
            case installedVersions = "installed_versions"
            case currentVersion = "current_version"
        }
    }

    /// Homebrew reported a cask's installed version as a single string before 4.0 and as a list
    /// since, like a formula's.
    private struct Versions: Decodable {
        let values: [String]

        init(from decoder: any Decoder) throws {
            let container = try decoder.singleValueContainer()
            if let list = try? container.decode([String].self) {
                values = list
            } else {
                values = [try container.decode(String.self)]
            }
        }
    }
}
