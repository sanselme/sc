// SPDX-License-Identifier: GPL-3.0
// Copyright (c) 2026 Schubert Anselme <schubert@anselm.es>

import Configuration
public import ArgumentParser

public struct ServerOption: AsyncParsableCommand {
  @Option(name: .shortAndLong, help: "The server port (default: 8080)")
  var port: Int?

  public init() {}
}

public extension ServerOption {
  func validate(flags: inout Flags) throws {
    if let port, !AppConfig.validPorts.contains(port) {
      throw ValidationError(
        "Port must be between \(AppConfig.validPorts.lowerBound) and \(AppConfig.validPorts.upperBound), got \(port)."
      )
    }

    if let port {
      flags["server.port"] = ConfigValue(.int(port), isSecret: false)
    }
  }
}
