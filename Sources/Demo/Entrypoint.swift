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

  @OptionGroup var svr: ServerOption
  @OptionGroup var opts: ConfigOption

  // Only flags the user passed, so unset flags don't mask lower-priority sources.
  var flags: [AbsoluteConfigKey: ConfigValue] = [:]

  mutating func validate() throws {
    try svr.validate(flags: &flags)
    try opts.validate(flags: &flags)
  }

  func run() async throws {
    var logger = Logger(label: "demo")

    let appConfig = try await AppConfig.load(
      flags: flags,
      configFile: opts.config.map { FilePath($0) },
      logger: logger,
    )
    logger.logLevel = appConfig.log.level

    if let configFile = appConfig.configFile {
      logger.info("Using config file", metadata: ["path": "\(configFile)"])
    }
    logger.info("Starting server", metadata: ["port": "\(appConfig.server.port)"])
  }
}
