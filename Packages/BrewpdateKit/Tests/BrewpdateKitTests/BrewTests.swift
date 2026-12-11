import Foundation
import Testing
@testable import BrewpdateKit

struct BrewTests {
    @Test func upgradeCommandsSplitFormulaeAndCasksAndSkipPinned() {
        let packages = [
            OutdatedPackage(name: "wget", kind: .formula, installedVersions: ["1"], currentVersion: "2"),
            OutdatedPackage(name: "node", kind: .formula, installedVersions: ["1"], currentVersion: "2", isPinned: true),
            OutdatedPackage(name: "git", kind: .formula, installedVersions: ["1"], currentVersion: "2"),
            OutdatedPackage(name: "firefox", kind: .cask, installedVersions: ["1"], currentVersion: "2"),
        ]

        #expect(Brew.upgradeCommands(for: packages, greedy: false) == [
            ["upgrade", "--formula", "wget", "git"],
            ["upgrade", "--cask", "firefox"],
        ])
        #expect(Brew.upgradeCommands(for: Array(packages.suffix(1)), greedy: true) == [
            ["upgrade", "--cask", "--greedy", "firefox"],
        ])
        #expect(Brew.upgradeCommands(for: [packages[1]], greedy: false).isEmpty)
    }

    @Test func locatesTheFirstExecutable() {
        let found = Brew.locate(in: ["/a/brew", "/b/brew", "/c/brew"]) { $0 != "/a/brew" }
        #expect(found == URL(filePath: "/b/brew"))
        #expect(Brew.locate(in: ["/a/brew"]) { _ in false } == nil)
    }

    @Test func environmentLeadsToHomebrewFirst() {
        let brew = Brew(executable: URL(filePath: "/opt/homebrew/bin/brew"), askpass: URL(filePath: "/Applications/B.app/askpass"))
        let environment = brew.environment
        #expect(environment["PATH"] == "/opt/homebrew/bin:/opt/homebrew/sbin:/usr/bin:/bin:/usr/sbin:/sbin")
        #expect(environment["HOMEBREW_NO_AUTO_UPDATE"] == "1")
        #expect(environment["SUDO_ASKPASS"] == "/Applications/B.app/askpass")
    }

    @Test func errorMessagePrefersErrorLines() {
        let output = """
        ==> Upgrading 1 outdated package:
        Warning: something
        Error: wget: no bottle available!
        some trailing hint
        """
        #expect(Brew.errorMessage(in: output) == "Error: wget: no bottle available!")
        #expect(Brew.errorMessage(in: "a\nb\n\nc\nd\n") == "b\nc\nd")
    }
}

/// Runs the real process machinery against a stand-in for `brew`.
struct FakeBrewTests {
    /// Writes a shell script that prints `stdout` and `stderr` and exits with `status`.
    private func fakeBrew(stdout: String, stderr: String = "", status: Int32 = 0) throws -> Brew {
        let directory = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let script = directory.appending(path: "brew")
        let body = """
        #!/bin/sh
        cat <<'EOF'
        \(stdout)
        EOF
        printf '%s' '\(stderr)' >&2
        exit \(status)
        """
        try body.write(to: script, atomically: true, encoding: .utf8)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: script.path)
        return Brew(executable: script)
    }

    @Test func readsOutdatedPackagesEvenWithAnErrorStatus() async throws {
        let brew = try fakeBrew(
            stdout: #"{"formulae": [{"name": "wget", "installed_versions": ["1"], "current_version": "2"}], "casks": []}"#,
            status: 1
        )
        let packages = try await brew.outdated(greedy: false)
        #expect(packages.map(\.name) == ["wget"])
    }

    @Test func reportsTheErrorLineOfAFailedCommand() async throws {
        let brew = try fakeBrew(stdout: "", stderr: "Warning: x\nError: No such service: foo\n", status: 1)
        await #expect(throws: BrewError.commandFailed(
            arguments: ["services", "start", "foo"],
            status: 1,
            message: "Error: No such service: foo"
        )) {
            try await brew.perform(.start, on: "foo")
        }
    }

    @Test func rejectsOutputThatIsNotJSON() async throws {
        let brew = try fakeBrew(stdout: "not json")
        await #expect(throws: BrewError.unreadableOutput(arguments: ["outdated", "--json=v2", "--greedy"])) {
            try await brew.outdated(greedy: true)
        }
    }

    @Test func streamsWholeLines() async throws {
        // Long enough to arrive in several reads, with multi-byte characters across the boundaries.
        let lines = (1...2_000).map { "Zeile \($0) – Grüße 🍺" }
        let brew = try fakeBrew(stdout: lines.joined(separator: "\n"))
        let received = Lines()
        try await brew.upgrade(
            [OutdatedPackage(name: "x", kind: .formula, installedVersions: ["1"], currentVersion: "2")],
            greedy: false
        ) { received.append($0) }

        #expect(received.all == ["==> brew upgrade --formula x"] + lines)
    }
}

private final class Lines: @unchecked Sendable {
    private let lock = NSLock()
    private var lines: [String] = []
    func append(_ line: String) { lock.withLock { lines.append(line) } }
    var all: [String] { lock.withLock { lines } }
}
