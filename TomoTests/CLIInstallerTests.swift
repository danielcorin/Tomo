import Foundation
import Testing
@testable import Tomo

@MainActor
struct CLIInstallerTests {
    @Test func installsAndUpgradesTheLinkWithoutReplacingUnrelatedFiles() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("TomoCLIInstallerTests-" + UUID().uuidString, isDirectory: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let destination = root.appendingPathComponent("bin/tomo")
        let installed = try CLIInstaller.install(at: destination)
        #expect(installed == destination.standardizedFileURL)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: destination.path)
            == CLIInstaller.bundledCLIURL.path)
        #expect(try CLIInstaller.install(at: destination) == installed)

        // Simulate installing from a new app while the old app's link still exists.
        let oldApp = root.appendingPathComponent("Tomo-old.app", isDirectory: true)
        let contents = oldApp.appendingPathComponent("Contents", isDirectory: true)
        try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
        let identifier = try #require(Bundle.main.bundleIdentifier)
        let plist = try PropertyListSerialization.data(fromPropertyList: [
            "CFBundleIdentifier": identifier, "CFBundlePackageType": "APPL",
        ], format: .xml, options: 0)
        try plist.write(to: contents.appendingPathComponent("Info.plist"))
        try FileManager.default.removeItem(at: destination)
        try FileManager.default.createSymbolicLink(at: destination,
            withDestinationURL: contents.appendingPathComponent("Helpers/tomo"))
        _ = try CLIInstaller.install(at: destination)
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: destination.path)
            == CLIInstaller.bundledCLIURL.path)

        try FileManager.default.removeItem(at: destination)
        let original = Data("unrelated command".utf8)
        try original.write(to: destination)
        #expect(throws: (any Error).self) { try CLIInstaller.install(at: destination) }
        #expect(try Data(contentsOf: destination) == original)

        try FileManager.default.removeItem(at: destination)
        let unrelated = root.appendingPathComponent("unrelated-command")
        try FileManager.default.createSymbolicLink(at: destination, withDestinationURL: unrelated)
        #expect(throws: (any Error).self) { try CLIInstaller.install(at: destination) }
        #expect(try FileManager.default.destinationOfSymbolicLink(atPath: destination.path) == unrelated.path)
    }
}
