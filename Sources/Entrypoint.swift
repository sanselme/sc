import ArgumentParser
import Configuration
import Logging
import SystemPackage

@main
struct Entrypoint: AsyncParsableCommand {
    static let configuration = CommandConfiguration(
        commandName: "demo",
        version: "0.1.0",
    )

    @Option(name: .shortAndLong, help: "The server port")
    var port: Int?

    @Option(name: .shortAndLong, help: "The config file")
    var config: String = "config.yaml"

    static let validPorts = 1...65535

    func validate() throws {
        if let port, !Self.validPorts.contains(port) {
            throw ValidationError("Port must be between \(Self.validPorts.lowerBound) and \(Self.validPorts.upperBound), got \(port).")
        }
        if config.allSatisfy(\.isWhitespace) {
            throw ValidationError("Config file path must not be empty.")
        }
        if !config.hasSuffix(".yaml") && !config.hasSuffix(".yml") {
            throw ValidationError("Config file must be a .yaml or .yml file, got '\(config)'.")
        }
    }

    func run() async throws {
        let logger = Logger(label: "demo")

        // 1. Create a dictionary of the parsed arguments
        var args: [AbsoluteConfigKey: ConfigValue] = [:]
        if let port {
            args["server.port"] = ConfigValue(.int(port), isSecret: false)
        }

        // 2. Set up the configuration reader
        // 3. Layer the providers (highest priority first)
        let reader = ConfigReader(providers: [
            InMemoryProvider(values: args),
            EnvironmentVariablesProvider(),
            try await FileProvider<YAMLSnapshot>(filePath: FilePath(config), allowMissing: true),
        ])

        // 4. Read the final resolved value
        let resolvedPort = reader.int(forKey: "server.port", default: 8080)
        guard Self.validPorts.contains(resolvedPort) else {
            throw ValidationError("Resolved server.port \(resolvedPort) is out of range \(Self.validPorts).")
        }
        logger.info("Starting server", metadata: ["port": "\(resolvedPort)"])
    }
}
