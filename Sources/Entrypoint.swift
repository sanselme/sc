import ArgumentParser
import Configuration
import Logging
import SystemPackage

@main
struct Entrypoint: AsyncParsableCommand {
  static let configuration = CommandConfiguration(
    commandName: "demo",
    version: "0.1.0",
  )

  @Option(name: .shortAndLong, help: "The server port (default: 8080)")
  var port: Int?

  @Option(name: .shortAndLong, help: "The config file (default: ./config.yaml, if present)")
  var config: String?

  func validate() throws {
    if let port, !AppConfig.validPorts.contains(port) {
      throw ValidationError(
        "Port must be between \(AppConfig.validPorts.lowerBound) and \(AppConfig.validPorts.upperBound), got \(port)."
      )
    }
    if let config {
      if config.allSatisfy(\.isWhitespace) {
        throw ValidationError("Config file path must not be empty.")
      }
      if !config.hasSuffix(".yaml") && !config.hasSuffix(".yml") {
        throw ValidationError("Config file must be a .yaml or .yml file, got '\(config)'.")
      }
    }
  }

  func run() async throws {
    let logger = Logger(label: "demo")

    // Only flags the user passed, so unset flags don't mask lower-priority sources.
    var flags: [AbsoluteConfigKey: ConfigValue] = [:]
    if let port {
      flags["server.port"] = ConfigValue(.int(port), isSecret: false)
    }

    let appConfig = try await AppConfig.load(
      flags: flags,
      configFile: config.map { FilePath($0) },
      logger: logger,
    )
    logger.info("Starting server", metadata: ["port": "\(appConfig.server.port)"])
  }
}
