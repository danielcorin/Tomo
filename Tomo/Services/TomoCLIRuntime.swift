import AppKit
import Foundation
import OSLog

@MainActor
final class TomoCLIRuntime {
  static let shared = TomoCLIRuntime()

  private let logger = Logger(subsystem: AppConfig.loggingSubsystem, category: "TomoCLI")
  private var server: LocalSocketServer?

  private init() {}

  func start() {
    guard server == nil else { return }

    let server = LocalSocketServer(streamingHandler: { request in
      await TomoCLICommandService.shared.responses(for: request)
    })

    do {
      try server.start()
      self.server = server
    } catch {
      logger.error(
        "Could not start the Tomo CLI service: \(error.localizedDescription, privacy: .public)")
    }
  }

  func stop() {
    server?.stop()
    server = nil
  }

}
