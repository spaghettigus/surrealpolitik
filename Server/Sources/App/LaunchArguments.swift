/// What the command line and environment ask for, read before Vapor reads them.
///
/// `arguments` are the ones after the executable's name, as in `Environment.commandInput`.
public enum LaunchArguments {
  public struct InvalidPort: Error, Equatable, CustomStringConvertible {
    public let value: String
    public var description: String { "PORT must be a number from 1 to 65535, not \"\(value)\"" }
  }

  /// Whether this run serves players. Only such a run may take matches over or drain other servers,
  /// and Vapor boots the application before every command, `--help` included.
  public static func serves(_ arguments: [String]) -> Bool {
    // Vapor's global flags that print something instead of running the command.
    guard !arguments.contains(where: { ["--help", "-h", "--autocomplete"].contains($0) }) else {
      return false
    }
    // Without a command name Vapor serves.
    guard let command = arguments.first else { return true }
    return command == "serve" || command.hasPrefix("-")
  }

  /// The port `PORT` asks for, which Cloud Run sets and Vapor does not read. `nil` when it is unset
  /// or a `--port` flag overrules it.
  public static func port(environment: String?, arguments: [String]) throws(InvalidPort) -> Int? {
    let hasFlag = arguments.contains { $0 == "--port" || $0 == "-p" || $0.hasPrefix("--port=") }
    guard !hasFlag, let environment else { return nil }
    guard let port = Int(environment), (1...65_535).contains(port) else {
      throw InvalidPort(value: environment)
    }
    return port
  }
}
