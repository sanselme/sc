import Configuration
import Logging
import SystemPackage

/// The resolved application configuration, like a struct filled by `viper.Unmarshal`.
struct AppConfig: Equatable {
  static let validPorts = 1...65535

  /// The prefix for environment variables, like `viper.SetEnvPrefix`: `server.port` → `DEMO_SERVER_PORT`.
  static let envPrefix: ConfigKey = "demo"

  /// The config file read when `--config` isn't passed. Unlike an explicit path, it may be missing.
  static let defaultConfigFile: FilePath = "config.yaml"

  /// Values used when no other source sets a key, like `viper.SetDefault`.
  static let defaults: [AbsoluteConfigKey: ConfigValue] = [
    "server.port": ConfigValue(.int(8080), isSecret: false)
  ]

  var server: Server

  /// Reads and validates every key from `reader`.
  init(reader: ConfigReader) throws {
    let port = try reader.requiredInt(forKey: "server.port")
    guard Self.validPorts.contains(port) else {
      throw ConfigError(
        "server.port must be between \(Self.validPorts.lowerBound) and \(Self.validPorts.upperBound), got \(port)."
      )
    }
    server = Server(port: port)
  }

  /// Layers the sources (highest priority first): flags, environment, config file, defaults.
  ///
  /// - Parameters:
  ///   - flags: Values from flags the user actually passed.
  ///   - configFile: An explicit config file, which must exist. When `nil`, `defaultConfigFile` is read if present.
  ///   - environment: Environment variables to use instead of the process environment, for tests.
  static func load(
    flags: [AbsoluteConfigKey: ConfigValue],
    configFile: FilePath?,
    environment: [String: String]? = nil,
    logger: Logger
  ) async throws -> AppConfig {
    let env =
      environment.map { EnvironmentVariablesProvider(environmentVariables: $0) }
      ?? EnvironmentVariablesProvider()
    let reader = ConfigReader(
      providers: [
        InMemoryProvider(values: flags),
        env.prefixKeys(with: envPrefix),
        try await FileProvider<YAMLSnapshot>(
          filePath: configFile ?? defaultConfigFile,
          allowMissing: configFile == nil,
        ),
        InMemoryProvider(values: defaults),
      ],
      accessReporter: AccessLogger(logger: logger),
    )
    return try AppConfig(reader: reader)
  }
}

extension AppConfig {
  struct Server: Equatable {
    var port: Int
  }
}

/// An invalid configuration value. Reported as a plain `Error: …` with exit code 1, without usage.
struct ConfigError: Error, CustomStringConvertible {
  var description: String

  init(_ description: String) {
    self.description = description
  }
}
