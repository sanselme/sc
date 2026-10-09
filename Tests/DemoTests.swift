// SPDX-License-Identifier: GPL-3.0
// Copyright (c) 2026 Schubert Anselme <schubert@anselm.es>

import Configuration
import Foundation
import Logging
import SystemPackage
import Testing

@testable import demo

private let logger = Logger(label: "demo-tests")

/// A test fixture with its own temporary directory, removed after each test.
///
/// Swift Testing creates a new suite instance per test, so `deinit` runs as its teardown.
class TempDirectoryFixture {
  let directory: FilePath

  init() throws {
    let url = FileManager.default.temporaryDirectory
      .appendingPathComponent("demo-tests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    directory = FilePath(url.path)
  }

  deinit {
    try? FileManager.default.removeItem(atPath: directory.string)
  }

  /// Writes `contents` to `name`, creating intermediate directories, and returns its path.
  @discardableResult
  func file(_ name: FilePath, _ contents: String) throws -> FilePath {
    let path = directory.pushing(name)
    try FileManager.default.createDirectory(
      atPath: path.removingLastComponent().string, withIntermediateDirectories: true)
    try contents.write(toFile: path.string, atomically: true, encoding: .utf8)
    return path
  }

  /// Loads the config with no search paths, unless given, so the real ./config.yaml isn't read.
  func load(
    flags: [AbsoluteConfigKey: ConfigValue] = [:],
    environment: [String: String] = [:],
    file: FilePath? = nil,
    searchPaths: [FilePath] = []
  ) async throws -> AppConfig {
    try await AppConfig.load(
      flags: flags,
      configFile: file,
      environment: environment,
      searchPaths: searchPaths,
      logger: logger,
    )
  }
}

@Suite final class Precedence: TempDirectoryFixture {
  @Test func defaultWhenNothingIsSet() async throws {
    let config = try await load()
    #expect(config.server.port == 8080)
    #expect(config.log.level == .info)
    #expect(config.configFile == nil)
  }

  @Test func fileOverridesDefault() async throws {
    let file = try file("config.yaml", "server:\n  port: 443\n")
    #expect(try await load(file: file).server.port == 443)
  }

  @Test func environmentOverridesFile() async throws {
    let file = try file("config.yaml", "server:\n  port: 443\n")
    let config = try await load(environment: ["DEMO_SERVER_PORT": "7000"], file: file)
    #expect(config.server.port == 7000)
  }

  @Test func flagOverridesEnvironment() async throws {
    let file = try file("config.yaml", "server:\n  port: 443\n")
    let config = try await load(
      flags: ["server.port": ConfigValue(.int(9000), isSecret: false)],
      environment: ["DEMO_SERVER_PORT": "7000"],
      file: file,
    )
    #expect(config.server.port == 9000)
  }

  @Test func unprefixedEnvironmentIsIgnored() async throws {
    #expect(try await load(environment: ["SERVER_PORT": "7000"]).server.port == 8080)
  }
}

@Suite final class LogLevel: TempDirectoryFixture {
  @Test func fromFile() async throws {
    let file = try file("config.yaml", "log:\n  level: warning\n")
    #expect(try await load(file: file).log.level == .warning)
  }

  @Test func environmentIsCaseInsensitive() async throws {
    #expect(try await load(environment: ["DEMO_LOG_LEVEL": "DEBUG"]).log.level == .debug)
  }

  @Test func flagOverridesEnvironment() async throws {
    let config = try await load(
      flags: ["log.level": ConfigValue(.string("trace"), isSecret: false)],
      environment: ["DEMO_LOG_LEVEL": "error"],
    )
    #expect(config.log.level == .trace)
  }

  @Test func invalidLevelFails() async throws {
    await #expect(throws: ConfigError.invalidLogLevel("loud")) {
      try await self.load(environment: ["DEMO_LOG_LEVEL": "loud"])
    }
  }
}

@Suite final class ConfigFileSearch: TempDirectoryFixture {
  @Test func findsFileInSearchPath() async throws {
    let file = try file("etc/config.yaml", "server:\n  port: 443\n")
    let config = try await load(searchPaths: [directory.appending("etc")])
    #expect(config.configFile == file)
    #expect(config.server.port == 443)
  }

  @Test func earlierSearchPathWins() async throws {
    let first = try file("home/config.yaml", "server:\n  port: 1111\n")
    try file("etc/config.yaml", "server:\n  port: 2222\n")
    let config = try await load(
      searchPaths: [directory.appending("home"), directory.appending("etc")])
    #expect(config.configFile == first)
    #expect(config.server.port == 1111)
  }

  @Test func findsJSONFile() async throws {
    try file("config.json", #"{"server": {"port": 3000}}"#)
    #expect(try await load(searchPaths: [directory]).server.port == 3000)
  }

  @Test func noFileFoundUsesDefaults() async throws {
    let config = try await load(searchPaths: [directory.appending("missing")])
    #expect(config.configFile == nil)
    #expect(config.server.port == 8080)
  }

  @Test func explicitFileSkipsSearch() async throws {
    try file("config.yaml", "server:\n  port: 1111\n")
    let explicit = try file("custom.json", #"{"server": {"port": 2222}}"#)
    let config = try await load(file: explicit, searchPaths: [directory])
    #expect(config.configFile == explicit)
    #expect(config.server.port == 2222)
  }

  @Test func defaultSearchPaths() {
    #expect(
      AppConfig.defaultSearchPaths(home: "/Users/me") == [
        ".", "/Users/me/.config/demo", "/etc/demo",
      ])
    #expect(AppConfig.defaultSearchPaths(home: nil) == [".", "/etc/demo"])
  }
}

@Suite final class Validation: TempDirectoryFixture {
  @Test func explicitMissingFileFails() async throws {
    await #expect(throws: (any Error).self) {
      try await self.load(file: self.directory.appending("missing.yaml"))
    }
  }

  @Test func unsupportedFormatFails() async throws {
    let file = try file("config.toml", "")
    await #expect(throws: ConfigError.unsupportedFileFormat(file)) {
      try await self.load(file: file)
    }
  }

  @Test func outOfRangePortFails() async throws {
    await #expect(throws: ConfigError.portOutOfRange(70000)) {
      try await self.load(environment: ["DEMO_SERVER_PORT": "70000"])
    }
  }

  @Test func nonIntegerPortFails() async throws {
    await #expect(throws: (any Error).self) {
      try await self.load(environment: ["DEMO_SERVER_PORT": "abc"])
    }
  }
}
