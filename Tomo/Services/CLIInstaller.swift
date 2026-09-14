import AppKit
import Foundation

@MainActor
enum CLIInstaller {
  static var suggestedDestinationURL: URL {
    FileManager.default.homeDirectoryForCurrentUser
      .appendingPathComponent(".local/bin", isDirectory: true)
      .appendingPathComponent("tomo")
  }

  static var bundledCLIURL: URL {
    Bundle.main.bundleURL
      .appendingPathComponent("Contents/Helpers", isDirectory: true)
      .appendingPathComponent("tomo")
  }

  static func installAndPresentResult() {
    let panel = NSSavePanel()
    panel.title = "Install Tomo CLI"
    panel.message = "Choose where to install the tomo command. ~/.local/bin is recommended."
    panel.prompt = "Install"
    panel.nameFieldStringValue = "tomo"
    panel.directoryURL = suggestedDestinationURL.deletingLastPathComponent()
    panel.canCreateDirectories = true
    panel.showsTagField = false

    guard panel.runModal() == .OK, let destinationURL = panel.url else {
      return
    }

    let alert = NSAlert()

    do {
      let installedURL = try install(at: destinationURL)
      alert.messageText = "Tomo CLI Installed"
      alert.informativeText =
        "Installed at \(installedURL.path). Make sure its folder is in your PATH."
      alert.alertStyle = .informational
    } catch {
      alert.messageText = "Could Not Install Tomo CLI"
      alert.informativeText = error.localizedDescription
      alert.alertStyle = .warning
    }

    alert.addButton(withTitle: "OK")
    alert.runModal()
  }

  static func install(at destinationURL: URL) throws -> URL {
    let fileManager = FileManager.default
    let destinationURL = destinationURL.standardizedFileURL
    guard fileManager.isExecutableFile(atPath: bundledCLIURL.path) else {
      throw CompanionError.unavailable(
        "The bundled tomo CLI is missing. Rebuild or reinstall Tomo."
      )
    }

    let directory = destinationURL.deletingLastPathComponent()
    try fileManager.createDirectory(
      at: directory,
      withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o755]
    )

    if let existingDestination = try? fileManager.destinationOfSymbolicLink(
      atPath: destinationURL.path)
    {
      let existingURL = resolvedSymlinkDestination(
        existingDestination,
        relativeTo: destinationURL
      )
      if existingURL.standardizedFileURL == bundledCLIURL.standardizedFileURL {
        return destinationURL
      }
      guard isTomoCLI(existingURL) else {
        throw existingFileError(at: destinationURL)
      }
      try fileManager.removeItem(at: destinationURL)
    } else if fileManager.fileExists(atPath: destinationURL.path) {
      throw existingFileError(at: destinationURL)
    }

    try fileManager.createSymbolicLink(at: destinationURL, withDestinationURL: bundledCLIURL)
    return destinationURL
  }

  private static func resolvedSymlinkDestination(
    _ destination: String,
    relativeTo linkURL: URL
  ) -> URL {
    if destination.hasPrefix("/") {
      return URL(fileURLWithPath: destination).standardizedFileURL
    }
    return
      linkURL
      .deletingLastPathComponent()
      .appendingPathComponent(destination)
      .standardizedFileURL
  }

  private static func isTomoCLI(_ url: URL) -> Bool {
    guard url.lastPathComponent == "tomo" else { return false }

    var candidate = url.deletingLastPathComponent()
    while candidate.path != "/" {
      if candidate.pathExtension == "app" {
        if let bundleIdentifier = Bundle(url: candidate)?.bundleIdentifier {
          return bundleIdentifier == Bundle.main.bundleIdentifier
        }

        let expectedCLI = candidate
          .appendingPathComponent("Contents/Helpers", isDirectory: true)
          .appendingPathComponent("tomo")
          .standardizedFileURL
        let bundleName = candidate.deletingPathExtension().lastPathComponent
        let isKnownTomoBundleName = bundleName == "Tomo" || bundleName.hasPrefix("Tomo-beta-")
        let isApplicationsBundle = candidate.deletingLastPathComponent().path == "/Applications"
        return url.standardizedFileURL == expectedCLI &&
          isKnownTomoBundleName && isApplicationsBundle
      }
      candidate.deleteLastPathComponent()
    }
    return false
  }

  private static func existingFileError(at destinationURL: URL) -> CompanionError {
    CompanionError.unavailable(
      "A file already exists at \(destinationURL.path). Move it before installing Tomo's CLI."
    )
  }
}
