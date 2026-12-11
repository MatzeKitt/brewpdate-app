import Foundation
import Testing
@testable import BrewpdateKit

struct OutdatedDecodingTests {
    @Test func decodesFormulaeAndCasksSortedByName() throws {
        let json = """
        {
          "formulae": [
            {"name": "wget", "installed_versions": ["1.24.5"], "current_version": "1.25.0", "pinned": false, "pinned_version": null},
            {"name": "Node", "installed_versions": ["22.1.0", "22.2.0"], "current_version": "23.0.0", "pinned": true, "pinned_version": "22.2.0"}
          ],
          "casks": [
            {"name": "firefox", "installed_versions": ["130.0"], "current_version": "131.0"}
          ]
        }
        """
        let packages = try OutdatedPackage.decodeList(from: Data(json.utf8))

        #expect(packages.map(\.name) == ["firefox", "Node", "wget"])
        #expect(packages[0] == OutdatedPackage(name: "firefox", kind: .cask, installedVersions: ["130.0"], currentVersion: "131.0"))
        #expect(packages[1].isPinned)
        #expect(packages[1].installedVersion == "22.2.0")
        #expect(packages[2].kind == .formula)
    }

    @Test func decodesCaskVersionAsSingleString() throws {
        let json = """
        {"formulae": [], "casks": [{"name": "iterm2", "installed_versions": "3.5.0", "current_version": "3.5.1"}]}
        """
        let packages = try OutdatedPackage.decodeList(from: Data(json.utf8))
        #expect(packages.first?.installedVersions == ["3.5.0"])
    }

    @Test func decodesEmptyLists() throws {
        #expect(try OutdatedPackage.decodeList(from: Data(#"{"formulae": [], "casks": []}"#.utf8)).isEmpty)
        #expect(try OutdatedPackage.decodeList(from: Data("{}".utf8)).isEmpty)
    }

    @Test func idsTellFormulaAndCaskApart() {
        let formula = OutdatedPackage(name: "docker", kind: .formula, installedVersions: ["1"], currentVersion: "2")
        let cask = OutdatedPackage(name: "docker", kind: .cask, installedVersions: ["1"], currentVersion: "2")
        #expect(formula.id != cask.id)
    }
}

struct ServiceDecodingTests {
    @Test func decodesServicesSortedByName() throws {
        let json = """
        [
          {"name": "nginx", "status": "error", "user": "matze", "file": "/x.plist", "exit_code": 1},
          {"name": "mailpit", "status": "started", "user": "matze", "file": "/y.plist", "exit_code": null},
          {"name": "dbus", "status": "none", "user": null, "file": "/z.plist", "exit_code": null},
          {"name": "redis", "status": "unknown", "user": "root", "file": "/r.plist", "exit_code": null}
        ]
        """
        let services = try BrewService.decodeList(from: Data(json.utf8))

        #expect(services.map(\.name) == ["dbus", "mailpit", "nginx", "redis"])
        #expect(services[0].status == .none)
        #expect(services[1].status == .started)
        #expect(services[2] == BrewService(name: "nginx", status: .error, user: "matze", exitCode: 1))
        #expect(services[3].status == .other("unknown"))
    }

    @Test func treatsNoOutputAsNoServices() throws {
        #expect(try BrewService.decodeList(from: Data()).isEmpty)
        #expect(try BrewService.decodeList(from: Data("\n".utf8)).isEmpty)
    }

    @Test func activeStatuses() {
        #expect(BrewService.Status.started.isActive)
        #expect(BrewService.Status.error.isActive)
        #expect(!BrewService.Status.stopped.isActive)
        #expect(!BrewService.Status.none.isActive)
    }
}
