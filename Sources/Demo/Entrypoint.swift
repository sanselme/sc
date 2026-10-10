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

  mutating func run() async throws {
    var logger = Logger(label: "demo")

    var flags: Flags = svr.flags()
    flags.merge(opts.flags()) { _, new in new }

    let appConfig = try await AppConfig.load(
      flags: flags,
      configFile: opts.config.map { FilePath($0) },
      logger: logger,
    )

    logger.logLevel = appConfig.log.level
    logger.info("Starting server", metadata: ["port": "\(appConfig.server.port)"])
  }
}
