// SPDX-License-Identifier: GPL-3.0
// Copyright (c) 2026 Schubert Anselme <schubert@anselm.es>

import Logging
public import SystemPackage

/// An invalid configuration value. Reported as a plain `Error: …` with exit code 1, without usage.
public enum ConfigError: Error, Equatable, CustomStringConvertible {
  case portOutOfRange(Int)
  case invalidLogLevel(String)
  case unsupportedFileFormat(FilePath)
}

public extension ConfigError {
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
