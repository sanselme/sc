import Configuration
import Foundation
import Logging
import SystemPackage

/// An invalid configuration value. Reported as a plain `Error: …` with exit code 1, without usage.
enum ConfigError: Error, Equatable, CustomStringConvertible {
  case portOutOfRange(Int)
  case invalidLogLevel(String)
  case unsupportedFileFormat(FilePath)

  var description: String {
    switch self {
    case .portOutOfRange(let port):
      "server.port must be between \(AppConfig.validPorts.lowerBound) and \(AppConfig.validPorts.upperBound), got \(port)."
    case .invalidLogLevel(let value):
      "log.level must be one of: \(Logger.Level.allCases.map(\.rawValue).joined(separator: ", ")), got '\(value)'."
    case .unsupportedFileFormat(let path):
      "Unsupported config file '\(path)', expected one of: \(AppConfig.supportedExtensions.joined(separator: ", "))."
    }
  }
}

/// The resolved application configuration, like a struct filled by `viper.Unmarshal`.
struct AppConfig: Equatable {
  static let validPorts = 1...65535

  /// The prefix for environment variables, like `viper.SetEnvPrefix`: `server.port` → `DEMO_SERVER_PORT`.
  static let envPrefix: ConfigKey = "demo"

  /// The config file name searched for when `--config` isn't passed, like `viper.SetConfigName`.
  static let configName = "config"

  /// Config file extensions and their formats, like `viper.SupportedExts`.
  static let supportedExtensions = ["yaml", "yml", "json"]

  /// Values used when no other source sets a key, like `viper.SetDefault`.
  static let defaults: [AbsoluteConfigKey: ConfigValue] = [
    "server.port": ConfigValue(.int(8080), isSecret: false),
    "log.level": ConfigValue(.string(Logger.Level.info.rawValue), isSecret: false),
  ]

  var server: Server
  var log: Log

  /// The config file that was read, if any, like `viper.ConfigFileUsed`.
  var configFile: FilePath?

  /// Reads and validates every key from `reader`.
  init(reader: ConfigReader, configFile: FilePath?) throws {
    let port = try reader.requiredInt(forKey: "server.port")
    guard Self.validPorts.contains(port) else {
      throw ConfigError.portOutOfRange(port)
    }
    server = Server(port: port)
    log = Log(level: try Self.logLevel(from: reader))
    self.configFile = configFile
  }

  /// Layers the sources (highest priority first): flags, environment, config file, defaults.
  ///
  /// - Parameters:
  ///   - flags: Values from flags the user actually passed.
  ///   - configFile: An explicit config file, which must exist. When `nil`, the first
  ///     `config.<ext>` found in `searchPaths` is read, if any.
  ///   - environment: Environment variables to use instead of the process environment, for tests.
  ///   - searchPaths: Directories to search for a config file, like `viper.AddConfigPath`.
  ///     Defaults to `defaultSearchPaths(home:)`.
  ///   - logger: The logger for config access events, at debug level.
  static func load(
    flags: [AbsoluteConfigKey: ConfigValue],
    configFile: FilePath?,
    environment: [String: String]? = nil,
    searchPaths: [FilePath]? = nil,
    logger: Logger
  ) async throws -> AppConfig {
    let environment = environment ?? ProcessInfo.processInfo.environment
    let file =
      configFile
      ?? findConfigFile(in: searchPaths ?? defaultSearchPaths(home: environment["HOME"]))

    var providers: [any ConfigProvider] = [
      InMemoryProvider(values: flags),
      EnvironmentVariablesProvider(environmentVariables: environment).prefixKeys(with: envPrefix),
    ]
    if let file {
      providers.append(try await fileProvider(at: file))
    }
    providers.append(InMemoryProvider(values: defaults))

    // The log level is itself configurable, so resolve it before reporting config access.
    var accessLogger = logger
    accessLogger.logLevel = try logLevel(from: ConfigReader(providers: providers))
    let reader = ConfigReader(
      providers: providers,
      accessReporter: AccessLogger(logger: accessLogger),
    )
    return try AppConfig(reader: reader, configFile: file)
  }

  /// The directories searched for a config file, highest priority first.
  static func defaultSearchPaths(home: String?) -> [FilePath] {
    var paths: [FilePath] = ["."]
    if let home {
      paths.append(FilePath(home).appending([".config", "demo"]))
    }
    paths.append("/etc/demo")
    return paths
  }

  /// Returns the first existing `config.<ext>` in `searchPaths`, like `viper.ReadInConfig`.
  static func findConfigFile(in searchPaths: [FilePath]) -> FilePath? {
    for directory in searchPaths {
      for ext in supportedExtensions {
        let candidate = directory.appending("\(configName).\(ext)")
        if FileManager.default.fileExists(atPath: candidate.string) {
          return candidate
        }
      }
    }
    return nil
  }

  /// Creates a provider for `path`, choosing the format from its extension.
  static func fileProvider(at path: FilePath) async throws -> any ConfigProvider {
    switch path.extension {
    case "yaml", "yml":
      return try await FileProvider<YAMLSnapshot>(filePath: path)
    case "json":
      return try await FileProvider<JSONSnapshot>(filePath: path)
    default:
      throw ConfigError.unsupportedFileFormat(path)
    }
  }
}

extension AppConfig {
  struct Server: Equatable {
    var port: Int
  }

  struct Log: Equatable {
    var level: Logger.Level
  }
}

fileprivate extension AppConfig {
  static func logLevel(from reader: ConfigReader) throws -> Logger.Level {
    let value = try reader.requiredString(forKey: "log.level")
    guard let level = Logger.Level(value) else {
      throw ConfigError.invalidLogLevel(value)
    }
    return level
  }
}
