import Foundation

enum ChatExportTransfer {
  static func preflight(_ request: TomoRequest) throws {
    guard request.command == .chatExport else { return }
    let destination = try destinationURL(for: request)

    var isDirectory: ObjCBool = false
    let exists = FileManager.default.fileExists(
      atPath: destination.path,
      isDirectory: &isDirectory
    )
    if exists, !isDirectory.boolValue {
      throw CompanionError.invalidArgument("The chat export destination must be a folder.")
    }
    if exists, !request.force {
      throw CompanionError.invalidArgument(
        "Export destination already exists. Pass --force to write into it."
      )
    }
  }

  static func install(
    response: TomoResponse,
    for request: TomoRequest,
    stagingRoot: URL = TomoCompanionPaths.chatExportStagingDirectory
  ) throws -> TomoResponse {
    guard request.command == .chatExport, response.success else { return response }
    guard let export = response.chatExport else {
      throw CompanionError.protocolFailure("Tomo did not provide the staged chat export.")
    }

    try preflight(request)
    let fileManager = FileManager.default
    let source = URL(fileURLWithPath: export.stagingPath, isDirectory: true)
      .standardizedFileURL
    let expectedParent = stagingRoot.standardizedFileURL
    guard source.deletingLastPathComponent() == expectedParent else {
      throw CompanionError.protocolFailure("Tomo returned an invalid chat export location.")
    }

    var sourceIsDirectory: ObjCBool = false
    guard fileManager.fileExists(atPath: source.path, isDirectory: &sourceIsDirectory),
          sourceIsDirectory.boolValue
    else {
      throw CompanionError.unavailable("The staged chat export is no longer available.")
    }

    let destination = try destinationURL(for: request)
    try fileManager.createDirectory(
      at: destination.deletingLastPathComponent(),
      withIntermediateDirectories: true
    )

    var destinationIsDirectory: ObjCBool = false
    if fileManager.fileExists(atPath: destination.path, isDirectory: &destinationIsDirectory) {
      guard destinationIsDirectory.boolValue else {
        throw CompanionError.invalidArgument("The chat export destination must be a folder.")
      }
      try mergeDirectory(from: source, into: destination, fileManager: fileManager)
    } else {
      try fileManager.moveItem(at: source, to: destination)
    }

    var installed = response
    installed.message = destination.path
    installed.chatExport = nil
    return installed
  }

  private static func destinationURL(for request: TomoRequest) throws -> URL {
    guard let path = request.path?.trimmingCharacters(in: .whitespacesAndNewlines),
          !path.isEmpty
    else {
      throw CompanionError.invalidArgument("Export path is required.")
    }
    return URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
  }

  private static func mergeDirectory(
    from source: URL,
    into destination: URL,
    fileManager: FileManager
  ) throws {
    let children = try fileManager.contentsOfDirectory(
      at: source,
      includingPropertiesForKeys: [.isDirectoryKey],
      options: [.skipsHiddenFiles]
    )

    for child in children {
      let target = destination.appendingPathComponent(child.lastPathComponent)
      let sourceIsDirectory = try child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory == true
      var targetIsDirectory: ObjCBool = false
      let targetExists = fileManager.fileExists(
        atPath: target.path,
        isDirectory: &targetIsDirectory
      )

      if sourceIsDirectory, targetExists, targetIsDirectory.boolValue {
        try mergeDirectory(from: child, into: target, fileManager: fileManager)
      } else if targetExists {
        guard !sourceIsDirectory, !targetIsDirectory.boolValue else {
          throw CompanionError.invalidArgument(
            "The existing export contains an incompatible item named '\(child.lastPathComponent)'."
          )
        }
        try fileManager.removeItem(at: target)
        try fileManager.moveItem(at: child, to: target)
      } else {
        try fileManager.moveItem(at: child, to: target)
      }
    }

    try fileManager.removeItem(at: source)
  }
}
