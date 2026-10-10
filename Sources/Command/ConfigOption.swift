// SPDX-License-Identifier: GPL-3.0
// Copyright (c) 2026 Schubert Anselme <schubert@anselm.es>

import Configuration
import System
public import ArgumentParser
public import Logging

public struct ConfigOption: AsyncParsableCommand {
  @Option(
    name: .shortAndLong,
    help: "The config file (default: first config.{yaml,yml,json} in ., ~/.config/demo, /etc/demo)",
  )
  public var config: String?

  @Option(
    help: ArgumentHelp(
      "The log level: \(Logger.Level.allCases.map(\.rawValue).joined(separator: ", ")) (default: info)",
      valueName: "level",
    ),
    transform: { value in
      // Case-insensitive, like `DEMO_LOG_LEVEL` and the config file.
      guard let level = Logger.Level(value) else {
        throw ValidationError(ConfigError.invalidLogLevel(value).description)
      }
      return level
    },
  )
  public var logLevel: Logger.Level?

  public init() {}
}

public extension ConfigOption {
  func validate() throws {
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

  func flags() -> Flags {
    var flags: Flags = [:]
    if let logLevel {
      flags["log.level"] = ConfigValue(.string(logLevel.rawValue), isSecret: false)
    }
    return flags
  }
}
