import SystemPackage
import Foundation
import Command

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
      atPath: path.removingLastComponent().string, withIntermediateDirectories: true,
    )
    try contents.write(toFile: path.string, atomically: true, encoding: .utf8)
    return path
  }

  /// Loads the config with no search paths, unless given, so the real ./config.yaml isn't read.
  func load(
    flags: Flags = [:],
    environment: [String: String] = [:],
    file: FilePath? = nil,
    searchPaths: [FilePath] = [],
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
