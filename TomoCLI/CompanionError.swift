import Foundation

public enum CompanionError: LocalizedError, Sendable {
  case invalidArgument(String)
  case notFound(String)
  case unavailable(String)
  case protocolFailure(String)

  public var errorDescription: String? {
    switch self {
    case .invalidArgument(let message),
      .notFound(let message),
      .unavailable(let message),
      .protocolFailure(let message):
      return message
    }
  }

  public var code: String {
    switch self {
    case .invalidArgument:
      return "invalid_argument"
    case .notFound:
      return "not_found"
    case .unavailable:
      return "unavailable"
    case .protocolFailure:
      return "protocol_failure"
    }
  }
}
