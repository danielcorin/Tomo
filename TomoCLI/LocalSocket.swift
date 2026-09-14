import Darwin
import Foundation

public final class LocalSocketServer: @unchecked Sendable {
  public typealias Handler = @Sendable (TomoRequest) async -> TomoResponse
  public typealias StreamingHandler =
    @Sendable (TomoRequest) async -> AsyncThrowingStream<TomoResponse, Error>

  private static let maximumFrameSize = 32 * 1_024 * 1_024
  private static let registryLock = NSLock()
  private static var registeredPaths: Set<String> = []

  private let path: String
  private let handler: StreamingHandler
  private let queue = DispatchQueue(label: "llc.wvlen.Tomo.companion-cli", qos: .userInitiated)
  private var descriptor: Int32 = -1
  private var lockDescriptor: Int32 = -1
  private var ownsRegisteredPath = false
  private var ownsSocketPath = false

  public init(
    path: String = TomoCompanionPaths.socketURL.path,
    handler: @escaping Handler
  ) {
    self.path = path
    self.handler = { request in
      AsyncThrowingStream { continuation in
        Task {
          continuation.yield(await handler(request))
          continuation.finish()
        }
      }
    }
  }

  public init(
    path: String = TomoCompanionPaths.socketURL.path,
    streamingHandler: @escaping StreamingHandler
  ) {
    self.path = path
    handler = streamingHandler
  }

  public func start() throws {
    guard descriptor < 0 else { return }

    let directory = URL(fileURLWithPath: path).deletingLastPathComponent()
    try FileManager.default.createDirectory(
      at: directory,
      withIntermediateDirectories: true,
      attributes: [.posixPermissions: 0o700]
    )
    Darwin.chmod(directory.path, S_IRWXU)

    guard Self.register(path: path) else {
      throw CompanionError.unavailable("Another Tomo instance already owns the local service.")
    }
    ownsRegisteredPath = true

    let lockPath = path + ".lock"
    lockDescriptor = Darwin.open(lockPath, O_CREAT | O_RDWR, S_IRUSR | S_IWUSR)
    guard lockDescriptor >= 0 else {
      releaseRegisteredPath()
      throw CompanionError.unavailable("Could not lock Tomo's local service.")
    }
    Darwin.chmod(lockPath, S_IRUSR | S_IWUSR)
    guard Darwin.lockf(lockDescriptor, F_TLOCK, 0) == 0 else {
      Darwin.close(lockDescriptor)
      lockDescriptor = -1
      releaseRegisteredPath()
      throw CompanionError.unavailable("Another Tomo instance already owns the local service.")
    }
    Darwin.unlink(path)

    descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    guard descriptor >= 0 else {
      throw CompanionError.unavailable("Could not create Tomo's local service socket.")
    }
    Self.disableSIGPIPE(for: descriptor)

    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
    guard path.utf8CString.count <= MemoryLayout.size(ofValue: address.sun_path) else {
      stop()
      throw CompanionError.unavailable("Tomo's local service path is too long.")
    }
    path.withCString { source in
      _ = Darwin.strlcpy(
        &address.sun_path.0,
        source,
        MemoryLayout.size(ofValue: address.sun_path)
      )
    }

    let bindResult = withUnsafePointer(to: &address) { pointer in
      pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        Darwin.bind(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
      }
    }
    guard bindResult == 0 else {
      stop()
      throw CompanionError.unavailable("Could not start Tomo's local service.")
    }
    ownsSocketPath = true
    guard Darwin.listen(descriptor, 16) == 0 else {
      stop()
      throw CompanionError.unavailable("Could not start Tomo's local service.")
    }

    Darwin.chmod(path, S_IRUSR | S_IWUSR)
    let listeningDescriptor = descriptor
    queue.async { [weak self] in
      self?.acceptLoop(listeningDescriptor: listeningDescriptor)
    }
  }

  public func stop() {
    if descriptor >= 0 {
      Darwin.shutdown(descriptor, SHUT_RDWR)
      Darwin.close(descriptor)
      descriptor = -1
    }
    if ownsSocketPath {
      Darwin.unlink(path)
      ownsSocketPath = false
    }
    if lockDescriptor >= 0 {
      Darwin.lockf(lockDescriptor, F_ULOCK, 0)
      Darwin.close(lockDescriptor)
      lockDescriptor = -1
    }
    releaseRegisteredPath()
  }

  deinit {
    stop()
  }

  private func acceptLoop(listeningDescriptor: Int32) {
    while true {
      let client = Darwin.accept(listeningDescriptor, nil, nil)
      guard client >= 0 else {
        if errno == EINTR { continue }
        return
      }
      Self.disableSIGPIPE(for: client)

      Task { [handler] in
        defer { Darwin.close(client) }
        var requestID = UUID()
        do {
          let data = try Self.readFrame(from: client)
          let request = try JSONDecoder.tomoCompanion.decode(TomoRequest.self, from: data)
          requestID = request.id
          let responses = await handler(request)
          for try await response in responses {
            try Self.writeFrame(JSONEncoder.tomoCompanion.encode(response), to: client)
          }
        } catch {
          let response = TomoResponse.failure(id: requestID, error: error)
          try? Self.writeFrame(JSONEncoder.tomoCompanion.encode(response), to: client)
        }
      }
    }
  }

  private static func register(path: String) -> Bool {
    registryLock.lock()
    defer { registryLock.unlock() }
    return registeredPaths.insert(path).inserted
  }

  private func releaseRegisteredPath() {
    guard ownsRegisteredPath else { return }
    Self.registryLock.lock()
    Self.registeredPaths.remove(path)
    Self.registryLock.unlock()
    ownsRegisteredPath = false
  }

  fileprivate static func writeFrame(_ data: Data, to descriptor: Int32) throws {
    guard data.count <= maximumFrameSize else {
      throw CompanionError.invalidArgument("The local message exceeded 32 MB.")
    }
    var length = UInt32(data.count).bigEndian
    try withUnsafeBytes(of: &length) { try writeAll($0, to: descriptor) }
    try data.withUnsafeBytes { try writeAll($0, to: descriptor) }
  }

  fileprivate static func readFrame(from descriptor: Int32) throws -> Data {
    var length = UInt32(0)
    try withUnsafeMutableBytes(of: &length) { try readAll($0, from: descriptor) }
    let count = Int(UInt32(bigEndian: length))
    guard count <= maximumFrameSize else {
      throw CompanionError.protocolFailure("The local message exceeded 32 MB.")
    }
    var data = Data(count: count)
    try data.withUnsafeMutableBytes { try readAll($0, from: descriptor) }
    return data
  }

  fileprivate static func disableSIGPIPE(for descriptor: Int32) {
    var enabled: Int32 = 1
    Darwin.setsockopt(
      descriptor,
      SOL_SOCKET,
      SO_NOSIGPIPE,
      &enabled,
      socklen_t(MemoryLayout<Int32>.size)
    )
  }

  private static func writeAll(_ bytes: UnsafeRawBufferPointer, to descriptor: Int32) throws {
    var written = 0
    while written < bytes.count {
      let result = Darwin.write(
        descriptor,
        bytes.baseAddress!.advanced(by: written),
        bytes.count - written
      )
      guard result > 0 else {
        throw CompanionError.unavailable("Tomo's local service disconnected.")
      }
      written += result
    }
  }

  private static func readAll(_ bytes: UnsafeMutableRawBufferPointer, from descriptor: Int32) throws
  {
    var readCount = 0
    while readCount < bytes.count {
      let result = Darwin.read(
        descriptor,
        bytes.baseAddress!.advanced(by: readCount),
        bytes.count - readCount
      )
      guard result > 0 else {
        throw CompanionError.unavailable("Tomo's local service disconnected.")
      }
      readCount += result
    }
  }
}

public enum LocalSocketClient {
  public static func send(
    _ request: TomoRequest,
    path: String = TomoCompanionPaths.socketURL.path
  ) throws -> TomoResponse {
    var finalResponse: TomoResponse?
    try stream(request, path: path) { response in
      if response.isFinal {
        finalResponse = response
      }
    }
    guard let finalResponse else {
      throw CompanionError.protocolFailure("Tomo closed the connection without a final response.")
    }
    return finalResponse
  }

  public static func stream(
    _ request: TomoRequest,
    path: String = TomoCompanionPaths.socketURL.path,
    onResponse: (TomoResponse) throws -> Void
  ) throws {
    let descriptor = Darwin.socket(AF_UNIX, SOCK_STREAM, 0)
    guard descriptor >= 0 else {
      throw CompanionError.unavailable("Could not connect to Tomo.")
    }
    LocalSocketServer.disableSIGPIPE(for: descriptor)
    defer { Darwin.close(descriptor) }

    var address = sockaddr_un()
    address.sun_family = sa_family_t(AF_UNIX)
    address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
    guard path.utf8CString.count <= MemoryLayout.size(ofValue: address.sun_path) else {
      throw CompanionError.unavailable("Tomo's local service path is too long.")
    }
    path.withCString { source in
      _ = Darwin.strlcpy(
        &address.sun_path.0,
        source,
        MemoryLayout.size(ofValue: address.sun_path)
      )
    }

    let result = withUnsafePointer(to: &address) { pointer in
      pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) {
        Darwin.connect(descriptor, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
      }
    }
    guard result == 0 else {
      throw CompanionError.unavailable("Tomo is not running. Open it and try again.")
    }

    try LocalSocketServer.writeFrame(JSONEncoder.tomoCompanion.encode(request), to: descriptor)
    var receivedFinalResponse = false
    while !receivedFinalResponse {
      let data = try LocalSocketServer.readFrame(from: descriptor)
      let response = try JSONDecoder.tomoCompanion.decode(TomoResponse.self, from: data)
      guard response.id == request.id else {
        throw CompanionError.protocolFailure("Tomo returned a response for a different request.")
      }
      try onResponse(response)
      receivedFinalResponse = response.isFinal
    }
  }
}
