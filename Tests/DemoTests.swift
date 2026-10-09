import Configuration
import Logging
import SystemPackage
import Testing

@testable import demo

private let logger = Logger(label: "demo-tests")

@Suite struct Precedence {
  @Test func defaultWhenNothingIsSet() async throws {
    #expect(try await port(file: try yamlFile("{}")) == 8080)
  }

  @Test func fileOverridesDefault() async throws {
    #expect(try await port(file: try yamlFile("server:\n  port: 443\n")) == 443)
  }

  @Test func environmentOverridesFile() async throws {
    let file = try yamlFile("server:\n  port: 443\n")
    #expect(try await port(environment: ["DEMO_SERVER_PORT": "7000"], file: file) == 7000)
  }

  @Test func flagOverridesEnvironment() async throws {
    let file = try yamlFile("server:\n  port: 443\n")
    let env = ["DEMO_SERVER_PORT": "7000"]
    #expect(try await port(flag: 9000, environment: env, file: file) == 9000)
  }

  @Test func unprefixedEnvironmentIsIgnored() async throws {
    #expect(try await port(environment: ["SERVER_PORT": "7000"], file: try yamlFile("{}")) == 8080)
  }
}

@Suite struct Validation {
  @Test func explicitMissingFileFails() async throws {
    await #expect(throws: (any Error).self) {
      try await port(file: "/nonexistent/demo.yaml")
    }
  }

  @Test func outOfRangePortFails() async throws {
    await #expect(throws: ConfigError.self) {
      try await port(environment: ["DEMO_SERVER_PORT": "70000"], file: try yamlFile("{}"))
    }
  }

  @Test func nonIntegerPortFails() async throws {
    await #expect(throws: (any Error).self) {
      try await port(environment: ["DEMO_SERVER_PORT": "abc"], file: try yamlFile("{}"))
    }
  }
}

/// Writes `contents` to a unique temporary YAML file and returns its path.
private func yamlFile(_ contents: String) throws -> FilePath {
  let path = FilePath("/tmp/demo-tests-\(UInt64.random(in: 0...UInt64.max)).yaml")
  let fd = try FileDescriptor.open(
    path, .writeOnly, options: [.create, .truncate], permissions: .ownerReadWrite)
  try fd.closeAfter { _ = try fd.writeAll(contents.utf8) }
  return path
}

private func port(
  flag: Int? = nil,
  environment: [String: String] = [:],
  file: FilePath? = nil
) async throws -> Int {
  var flags: [AbsoluteConfigKey: ConfigValue] = [:]
  if let flag {
    flags["server.port"] = ConfigValue(.int(flag), isSecret: false)
  }
  return try await AppConfig.load(
    flags: flags,
    configFile: file,
    environment: environment,
    logger: logger,
  ).server.port
}
