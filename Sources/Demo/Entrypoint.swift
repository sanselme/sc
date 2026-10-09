// SPDX-License-Identifier: GPL-3.0
// Copyright (c) 2026 Schubert Anselme <schubert@anselm.es>

import ArgumentParser
import Command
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

  @Option(
    name: .shortAndLong,
    help: "The config file (default: first config.{yaml,yml,json} in ., ~/.config/demo, /etc/demo)"
  )
  var config: String?

  @Option(
    help: ArgumentHelp(
      "The log level: \(Logger.Level.allCases.map(\.rawValue).joined(separator: ", ")) (default: info)",
      valueName: "level"
    ),
    transform: { value in
      // Case-insensitive, like `DEMO_LOG_LEVEL` and the config file.
      guard let level = Logger.Level(value) else {
        throw ValidationError(ConfigError.invalidLogLevel(value).description)
      }
      return level
    }
  )
  var logLevel: Logger.Level?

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
      guard let ext = FilePath(config).extension, AppConfig.supportedExtensions.contains(ext)
      else {
        throw ValidationError(
          "Config file must end in .\(AppConfig.supportedExtensions.joined(separator: ", .")), got '\(config)'."
        )
      }
    }
  }

  func run() async throws {
    var logger = Logger(label: "demo")

    // Only flags the user passed, so unset flags don't mask lower-priority sources.
    var flags: [AbsoluteConfigKey: ConfigValue] = [:]
    if let port {
      flags["server.port"] = ConfigValue(.int(port), isSecret: false)
    }
    if let logLevel {
      flags["log.level"] = ConfigValue(.string(logLevel.rawValue), isSecret: false)
    }

    let appConfig = try await AppConfig.load(
      flags: flags,
      configFile: config.map { FilePath($0) },
      logger: logger,
    )
    logger.logLevel = appConfig.log.level

    if let configFile = appConfig.configFile {
      logger.info("Using config file", metadata: ["path": "\(configFile)"])
    }
    logger.info("Starting server", metadata: ["port": "\(appConfig.server.port)"])
  }
}
