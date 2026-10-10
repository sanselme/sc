# demo

A reference Swift command-line tool that reproduces how a Go **cobra + viper** CLI handles flags
and configuration. It uses:

- [swift-argument-parser](https://github.com/apple/swift-argument-parser) in place of cobra
- [swift-configuration](https://github.com/apple/swift-configuration) in place of viper
- [swift-log](https://github.com/apple/swift-log) for logging

Use it to look up how a cobra/viper feature maps to Swift, where it's implemented here, and the
gotchas that aren't obvious from either library's docs.

The code is split into a reusable `Command` library (configuration loading and the shared option
groups) and a thin `demo` executable that wires them together.

## Table of contents

- [Requirements](#requirements)
- [Quick start](#quick-start)
- [Project layout](#project-layout)
- [Configuration](#configuration)
- [Mapping](#mapping)
- [Implementation checklist](#implementation-checklist)
- [Gotchas](#gotchas)
- [Not yet implemented](#not-yet-implemented)
- [Implementing viper.WatchConfig](#implementing-viperwatchconfig)
- [Contributing](#contributing)
- [License](#license)

## Requirements

You need Swift 6.4 or later and macOS 15 or later. SwiftPM downloads every dependency on the
first build.

## Quick start

```sh
cp config.example.yaml config.yaml      # optional; config.yaml is gitignored
cp example.env .env && source .env      # optional; the app doesn't read .env itself
swift run demo --help
swift run demo                          # port from config.yaml, else 8080
DEMO_SERVER_PORT=7000 swift run demo    # env overrides the file
swift run demo -p 9000 --log-level debug
swift test
```

## Project layout

The package has one library product, `Command`, and one executable, `demo`. The executable holds
only the `@main` command. Everything that decides what the config is lives in the library, so
another executable (or a test) can reuse it.

| Target      | Kind       | Path                                | Contents                                                                              |
| ----------- | ---------- | ----------------------------------- | ------------------------------------------------------------------------------------- |
| `Command`   | Library    | [Sources/Command/](Sources/Command) | `AppConfig`, `ConfigError`, and the `ServerOption` and `ConfigOption` groups          |
| `demo`      | Executable | [Sources/Demo/](Sources/Demo)       | `Entrypoint`, the `@main` command that merges the flags and calls `AppConfig.load`    |
| `DemoTests` | Tests      | [Tests/](Tests)                     | Swift Testing suites that use `@testable import Command` and a `TempDirectoryFixture` |

The public API of `Command` is `AppConfig`, `AppConfig.load`, the `Flags` typealias, `ConfigError`,
`ServerOption` and `ConfigOption`. Helpers such as `findConfigFile(in:)`, `fileProvider(at:)` and
`defaults` are internal, and the tests reach them with `@testable import`.

## Configuration

### Keys

| Key           | Flag          | Environment variable | Config file           | Default |
| ------------- | ------------- | -------------------- | --------------------- | ------- |
| `server.port` | `-p, --port`  | `DEMO_SERVER_PORT`   | `server: { port: … }` | `8080`  |
| `log.level`   | `--log-level` | `DEMO_LOG_LEVEL`     | `log: { level: … }`   | `info`  |

`server.port` must be between 1 and 65535. `log.level` is one of `trace`, `debug`, `info`,
`notice`, `warning`, `error` or `critical`, in any case.

`-c, --config <path>` picks the config file and isn't a key itself. Without it, the first
`config.yaml`, `config.yml` or `config.json` found in `.`, then `~/.config/demo`, then
`/etc/demo` is read. If none exists, only flags, env vars and defaults apply.

### Precedence

Highest priority first, same as viper:

1. **Flags**, but only flags the user actually passed (viper's `flag.Changed`)
2. **Environment variables** with the `DEMO_` prefix: `server.port` → `DEMO_SERVER_PORT`
3. **Config file**: `--config`, or the first file found in the search paths
4. **Defaults**

Each value comes from the highest source that sets it. For example, with `server.port: 443` in
the file, `DEMO_SERVER_PORT=7000` gives 7000 and `-p 9000` gives 9000.

## Mapping

| cobra / viper                                                | Swift                                                                                 | Where                                                                                                              |
| ------------------------------------------------------------ | ------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------ |
| `cobra.Command`                                              | `AsyncParsableCommand`                                                                | [Entrypoint.swift](Sources/Demo/Entrypoint.swift)                                                                  |
| `Flags().IntP("port", "p", …)`                               | `@Option(name: .shortAndLong) var port: Int?`                                         | [ServerOption.swift](Sources/Command/ServerOption.swift)                                                           |
| `Args` / `PreRunE` validation                                | `func validate() throws` on each option group                                         | [ServerOption.swift](Sources/Command/ServerOption.swift), [ConfigOption.swift](Sources/Command/ConfigOption.swift) |
| `Version`, help, `completion` command                        | Built in: `--version`, `--help`, `--generate-completion-script <shell>`               | ArgumentParser                                                                                                     |
| `viper.BindPFlag`                                            | `flags()` on each option group, loaded into an `InMemoryProvider` first in the list   | `run()` in [Entrypoint.swift](Sources/Demo/Entrypoint.swift) and `AppConfig.load`                                  |
| `viper.SetEnvPrefix` + `AutomaticEnv` + key replacer `.`→`_` | `EnvironmentVariablesProvider().prefixKeys(with: "demo")`                             | `AppConfig.load`                                                                                                   |
| `viper.SetConfigFile(path)`                                  | `FileProvider` with `allowMissing: false`                                             | `AppConfig.fileProvider(at:)`                                                                                      |
| `SetConfigName` + `AddConfigPath` + `ReadInConfig`           | `AppConfig.findConfigFile(in:)` over `defaultSearchPaths(home:)`                      | [AppConfig.swift](Sources/Command/AppConfig.swift)                                                                 |
| `SetConfigType` / `SupportedExts`                            | Choose `YAMLSnapshot` or `JSONSnapshot` from the extension                            | `AppConfig.fileProvider(at:)`                                                                                      |
| `viper.SetDefault`                                           | `InMemoryProvider(values: AppConfig.defaults)`, last in the list                      | [AppConfig.swift](Sources/Command/AppConfig.swift)                                                                 |
| `viper.Unmarshal(&cfg)`                                      | A typed `AppConfig` with `init(reader:configFile:)`, which reads and checks every key | [AppConfig.swift](Sources/Command/AppConfig.swift)                                                                 |
| `viper.ConfigFileUsed()`                                     | `AppConfig.configFile`                                                                | [AppConfig.swift](Sources/Command/AppConfig.swift)                                                                 |
| `"Using config file:"` message from the cobra template       | `logger.info("Using config file", …)`                                                 | `AppConfig.load`                                                                                                   |
| `cmd.SilenceUsage = true`                                    | Throw `ConfigError`, not `ValidationError`, for config errors                         | [ConfigError.swift](Sources/Command/ConfigError.swift)                                                             |
| `viper.Reset()` in tests                                     | Pass `environment:` and `searchPaths:` to `AppConfig.load`                            | [DemoTests.swift](Tests/DemoTests.swift)                                                                           |
| `viper.WatchConfig` + `OnConfigChange`                       | `ReloadingFileProvider` + `watchSnapshot`, run in a `ServiceGroup`                    | **Not implemented**, see [below](#implementing-viperwatchconfig)                                                   |

## Implementation checklist

These are the steps to give a new swift-configuration CLI viper's default behaviour. Each one is
implemented in this repo.

### 1. Pass only the flags the user actually set

Declare every config flag as an optional (`Int?`, `String?`), not with a default value. Give each
option group a `flags()` method that puts only the non-`nil` ones into a `Flags` dictionary, and
merge the groups in `run()`. A flag default such as `var port = 8080` would always win and hide the
env var and the config file. Show the default in the help text instead:
`help: "The server port (default: 8080)"`.

### 2. Keep defaults in one place

Put every default in `AppConfig.defaults`, read it with an `InMemoryProvider` at the bottom of
the provider list, and read values with `requiredInt`/`requiredString`, never with
`int(forKey:default:)`. Then a missing or wrong-type value fails clearly instead of quietly
falling back to a default written at the call site.

### 3. Prefix environment variables

`EnvironmentVariablesProvider()` on its own maps `server.port` to `SERVER_PORT`, which any other
tool may also set. Wrap it in `.prefixKeys(with: "demo")` to map it to `DEMO_SERVER_PORT`.
Names are built by splitting the key on `.`, uppercasing each part and joining with `_`. A
camelCase part like `readTimeout` becomes `READ_TIMEOUT`.

### 4. Treat an explicit config file differently from the default one

- `--config path` must exist (`allowMissing: false`), as viper's `ReadInConfig` errors after
  `SetConfigFile`.
- Without `--config`, search `.`, then `~/.config/demo`, then `/etc/demo` for
  `config.{yaml,yml,json}`. Use the first match, or no file at all.

### 5. Choose the format from the extension

swift-configuration has a separate file reader for each format, picked with a type
(`FileProvider<YAMLSnapshot>`, `FileProvider<JSONSnapshot>`), so switch on `path.extension`.
Check the same list of extensions (`AppConfig.supportedExtensions`) in `ConfigOption.validate()`
so a bad `--config` fails as a usage error.

### 6. Load into a typed config and check it once

`AppConfig.init(reader:configFile:)` is the only place keys are read and checked. Do the checks
there, not in the option groups' `validate()`, because values from env vars and the file never go
through `validate()`. Keep `validate()` for flag-only checks that should print usage.

### 7. Separate usage errors from config errors

ArgumentParser treats `ValidationError` as a usage error: it prints usage and exits 64. Any other
error prints only `Error: …` and exits 1. So use `ValidationError` for bad flags, and the
`ConfigError` enum for bad values from env vars or the file. The enum is `Equatable`, so tests
can check for an exact case.

### 8. Make the log level configurable

`log.level` comes from `--log-level`, `DEMO_LOG_LEVEL` or the file, and names are
case-insensitive. The config reader's own debug logging needs that level before the reader
exists, so `AppConfig.load` builds the reader twice: first with no logging, to read
`log.level`, then again with an `AccessLogger` set to that level. Run with `--log-level debug`
to see which source supplied each value.

### 9. Write tests that don't depend on the machine

Inject the environment and the search paths so tests never read the real process environment or
`./config.yaml`. Each test suite subclasses `TempDirectoryFixture`, which creates a temporary
directory in `init` and removes it in `deinit`. Swift Testing makes a new suite instance per
test, so this runs after every test.

## Gotchas

- **Listing traits replaces the defaults.** swift-configuration turns on `JSON` by default, but
  passing `traits: [...]` in `Package.swift` replaces that list. Include `.defaults` (as this
  package does) or name `"JSON"` yourself.
- **`MemberImportVisibility` needs direct dependencies.** `import Logging` fails unless
  `swift-log` is listed as a direct dependency of the target that imports it, even though
  swift-configuration already pulls it in. List each library on the `Command` target, not just on
  `demo`.
- **A library's imports must be `public` when its public API uses them.** With
  `InternalImportsByDefault`, `AppConfig` needs `public import Configuration`, `public import Logging`
  and `public import SystemPackage` because they appear in its public properties and methods.
- **Don't make library types flag types.** Making `Logger.Level` conform to
  `ExpressibleByArgument` would add a public conformance to a type this package doesn't own.
  Parse with `@Option(transform:)` instead, as `ConfigOption` does.
- **`FilePath` isn't created from a `String` variable automatically.** A string literal converts
  on its own, but a variable needs `FilePath(string)`.
- **Keys are case-sensitive.** viper lowercases every key. swift-configuration doesn't, so
  `Server.Port` in a YAML file is not `server.port`.
- **`CONFIG_ACCESS_LOG_FILE=<path>`** makes swift-configuration write every config lookup to a
  file. It's the quickest way to debug which source a value came from.

## Not yet implemented

| cobra / viper                          | How to do it in Swift                                                                                                                                                                                            |
| -------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `WatchConfig` / `OnConfigChange`       | See [below](#implementing-viperwatchconfig).                                                                                                                                                                     |
| Subcommands (`demo serve`)             | `CommandConfiguration(subcommands: [Serve.self])`. `--config` and `--log-level` are already shared through `ConfigOption`. Include it in each subcommand with `@OptionGroup`, as cobra's `PersistentFlags` does. |
| `viper.Set` (override at runtime)      | Put a `MutableInMemoryProvider` first in the provider list and call `setValue(_:forKey:)` on it.                                                                                                                 |
| `viper.IsSet`                          | Check `reader.string(forKey:) != nil` on a reader without the defaults provider.                                                                                                                                 |
| Remote key/value stores (etcd, Consul) | Write a custom `ConfigProvider`.                                                                                                                                                                                 |
| More formats (TOML, HCL, `.env`)       | Plist works with the `PropertyList` feature and `EnvironmentVariablesProvider(environmentFilePath:)` reads `.env` files. TOML and HCL need a custom `FileConfigSnapshot`.                                        |

## Implementing viper.WatchConfig

> [!IMPORTANT]
> This isn't implemented, because `demo` exits right after it starts and a watcher needs a
> long-running process. Add it once there's a real server. Hummingbird and Vapor already run
> inside a `ServiceGroup`, so adding the file reader to it takes very little code.

### How the two compare

| viper                                          | swift-configuration                                                                      |
| ---------------------------------------------- | ---------------------------------------------------------------------------------------- |
| `viper.WatchConfig()`                          | Read the file with `ReloadingFileProvider<Snapshot>` instead of `FileProvider<Snapshot>` |
| fsnotify, so changes are picked up immediately | Checks every `pollInterval` (15 s by default), and immediately on `SIGHUP`               |
| Starts its own goroutine                       | The reader is a `Service` and must run in a `ServiceGroup`                               |
| `OnConfigChange(func(e fsnotify.Event))`       | `reader.watchSnapshot { updates in for await snapshot in updates { … } }`                |
| Notices Kubernetes ConfigMap symlink swaps     | Also notices them: it checks the symlink target as well as the modification time         |

In both libraries:

- Only the file reloads. Flags and env vars are read once at startup.
- Nothing updates your config struct for you. Build a new `AppConfig` from each snapshot, as you
  would call `viper.Unmarshal` again inside `OnConfigChange`.
- Handling a bad edit is up to you. Keep the old config and log the error, don't crash.

### Steps

#### 1. Turn on reloading and add swift-service-lifecycle

The `Reloading` feature also turns on `Logging`. Under `MemberImportVisibility`,
`ServiceLifecycle` must be listed as a direct dependency of each target that imports it: `Command`
for the watcher service, `demo` for the `ServiceGroup`.

```swift
// Package.swift
.package(
  url: "https://github.com/apple/swift-configuration",
  from: "1.2.2",
  traits: [.defaults, "Logging", "Reloading", "YAML"],
),
.package(url: "https://github.com/swift-server/swift-service-lifecycle", from: "2.0.0"),
// target dependencies:
.product(name: "ServiceLifecycle", package: "swift-service-lifecycle"),
```

#### 2. Add a setting that turns watching on

Like viper apps that call `WatchConfig()` conditionally, add `--watch-config` (in
`ConfigOption`) / `DEMO_CONFIG_WATCH` / `config.watch`, plus `config.pollInterval`. Watching only makes sense when
a config file was found.

#### 3. Use the reloading reader when watching

In `AppConfig.fileProvider(at:)`, create a `ReloadingFileProvider` when watching. Keep a reference
to it as well as returning it, because it must also be added to the `ServiceGroup`:

```swift
case "yaml", "yml":
  if watch {
    let provider = try await ReloadingFileProvider<YAMLSnapshot>(
      filePath: path, pollInterval: .seconds(5), logger: logger)
    reloadingProvider = provider  // run in the ServiceGroup (step 7)
    return provider
  }
  return try await FileProvider<YAMLSnapshot>(filePath: path)
```

`AppConfig.load` then needs to return the `ConfigReader` and the reloading provider (if any)
along with the `AppConfig`, for example as a small `LoadedConfig` struct.

#### 4. Read from a snapshot

`watchSnapshot` delivers `ConfigSnapshotReader`s, which have the same
`requiredInt`/`requiredString` methods as `ConfigReader`. Change `AppConfig.init` to take a
`ConfigSnapshotReader`, and have `load` pass `reader.snapshot()`. Then the initial load and each
reload use the same code. Reading every key from one snapshot also means a config can't be built
from a mix of old and new values.

#### 5. Write a watcher service

This service handles changes, like `OnConfigChange`. The first value `watchSnapshot` delivers is
the current config, so skip it:

```swift
import ServiceLifecycle

struct ConfigWatcher: Service {
  let reader: ConfigReader
  let current: AppConfig
  let logger: Logger
  let onChange: @Sendable (AppConfig) -> Void

  func run() async throws {
    try await reader.watchSnapshot { updates in
      for await snapshot in updates.dropFirst().cancelOnGracefulShutdown() {
        do {
          let updated = try AppConfig(snapshot: snapshot, configFile: current.configFile)
          guard updated != current else { continue }
          if updated.server.port != current.server.port {
            logger.warning("server.port changed, restart required")
          }
          onChange(updated)
        } catch {
          // Same as viper: a bad edit keeps the old config running.
          logger.error("Ignoring invalid config change", metadata: ["error": "\(error)"])
        }
      }
    }
  }
}
```

#### 6. Decide what can change while running

| Key           | Without a restart? | How                                                                                                                                                                                                                               |
| ------------- | ------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `log.level`   | Yes                | `Logger` is a value type, so changing a copy changes nothing else. Keep the level in a shared `Mutex<Logger.Level>` (from the `Synchronization` module) and install a `LogHandler` that reads it, with `LoggingSystem.bootstrap`. |
| `server.port` | No                 | The socket is already open. Log a warning, as above. viper behaves the same.                                                                                                                                                      |

#### 7. Run everything in a ServiceGroup

In `Entrypoint.run()`, run the services in place of returning:

```swift
var services: [any Service] = [server, ConfigWatcher(...)]
if let reloadingProvider { services.append(reloadingProvider) }

let group = ServiceGroup(
  services: services,
  gracefulShutdownSignals: [.sigterm, .sigint],
  logger: logger,
)
try await group.run()
```

> [!WARNING]
> Don't include `SIGHUP` in `gracefulShutdownSignals` or `cancellationSignals`. The reloading
> provider uses it to trigger an immediate reload (`kill -HUP <pid>`).

#### 8. Test it

Write a config file in the `TempDirectoryFixture` directory, start the provider with a short
`pollInterval` in a task group, rewrite the file, and wait for the new value from
`watchSnapshot`. Also test that an invalid edit keeps the previous config.

## Contributing

Format and lint with the toolchain's `swift format`, which reads [.swift-format](.swift-format)
(2-space indent, 100-column lines). Run the tests before committing:

```sh
swift format -i -r Sources Tests Package.swift
swift format lint -r Sources Tests Package.swift
swift test
```

Start every Swift file with the SPDX license header:

```swift
// SPDX-License-Identifier: GPL-3.0
// Copyright (c) 2026 Schubert Anselme <schubert@anselm.es>
```

## License

This project is licensed under the GNU General Public License v3.0. See [LICENSE](LICENSE) for
details.
