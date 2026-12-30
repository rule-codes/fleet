#if Command
    import File_System
    import Fleet
    import Fleet_Source_Policy
    import Fleet_Source_Workspace
    import Source_Measurement
    import Source_Profile
    import Source_Repair
    import Synchronization
    import Testing

    @testable import Fleet_Source

    final class Tools: Swift.Sendable {
        struct Answers: Swift.Sendable {
            typealias Result = Fleet.Source.Engine.Process.Result

            var format: @Sendable ([Swift.String]) -> Swift.String = { _ in "" }
            var formatted: @Sendable (Swift.String) -> Result = { _ in .init(status: 64, output: "", diagnostics: "") }
            var lint: @Sendable ([Swift.String]) -> Swift.String = { _ in "[]" }
            var fix: @Sendable ([Swift.String]) -> Swift.Int32 = { _ in 0 }
            var profile: Swift.Int32 = 0
        }

        let answers = Mutex(Answers())
        let calls = Mutex<[(executable: Swift.String, arguments: [Swift.String], environment: [Swift.String: Swift.String])]>([])

        var process: Fleet.Source.Engine.Process {
            .init { [self] executable, arguments, _, environment in
                calls.withLock { $0.append((executable, arguments, environment)) }
                let answers = answers.withLock(\.self)
                switch arguments.first {
                case "--fail":
                    if let to = arguments.firstIndex(of: "--output") {
                        Fixture.createFile(arguments[to + 1], contents: Swift.Array("the \(arguments.last ?? "")".utf8))
                    }
                    return .init(status: 0, output: "", diagnostics: "")

                case "--profile":
                    return .init(status: answers.profile, output: "out", diagnostics: "profile refused, ")

                case "lint" where executable.hasSuffix("swift-format"):
                    let said = answers.format(Swift.Array(arguments.dropFirst(4)))
                    return .init(status: said.isEmpty ? 0 : 1, output: "", diagnostics: said)

                case "format":
                    return answers.formatted(arguments.last ?? "")

                default:
                    let files = arguments.filter { $0.hasSuffix(".swift") }
                    if arguments.contains("--fix") { return .init(status: answers.fix(arguments), output: "", diagnostics: "swiftlint said so") }
                    return .init(status: 0, output: answers.lint(files), diagnostics: "")
                }
            }
        }
    }

    struct Prepared {
        typealias Application = Fleet.Source.Application
        typealias Asset = Fleet.Source.Policy.Asset

        let folder: Folder
        let tools = Tools()
        let linter: Swift.String
        let root: Swift.String

        init(_ files: [Swift.String: Swift.String] = ["Sources/A/A.swift": "enum A {}\n"], named name: Swift.String = "package") throws {
            folder = try Folder()
            root = "\(folder.path)/\(name)"
            linter = try folder.write("the linter", to: "input/linter", posix: 0o755)
            try folder.write("// swift-tools-version: 6.4\n", to: "\(name)/Package.swift")
            try folder.write("/.source/\n", to: "\(name)/.gitignore")
            for (file, text) in files { try folder.write(text, to: "\(name)/\(file)") }
            try Fixture.gitRequiringSuccess(["init", "--quiet"], in: root)
            try add()
        }

        func text(_ name: Swift.String) -> Swift.String? {
            Fixture.readBytesIfPresent("\(root)/\(name)").map { Swift.String(decoding: $0, as: Swift.UTF8.self) }
        }

        func add() throws { try Fixture.gitRequiringSuccess(["add", "--all"], in: root) }

        func subject() throws -> Fleet.Source.Subject {
            try Fleet.Source.Workspace.subject(identity: "rule-codes/example@\(Swift.String(repeating: "a", count: 40))", root: root)
        }

        func pinned(_ name: Swift.String) throws -> Asset {
            let base = "https://example.org"
            return .init(name: name, digest: try folder.digest("the \(base)/\(name)"), origin: .release(base: base))
        }

        func prepare(
            _ application: Application? = nil,
            tools shared: Swift.Bool = false,
            swiftLint: Application.Executable = .published,
            linter: Application.Executable? = nil
        ) async throws -> Fleet.Source.Preparation {
            try await (application ?? .init(process: tools.process)).prepare(
                subject: subject(),
                xcodeApplication: nil,
                tools: shared ? File.Directory("\(folder.path)/shared") : nil,
                pinned: (swiftFormat: pinned("swift-format"), swiftLint: pinned("swiftlint")),
                swiftLint: swiftLint,
                linter: linter ?? .local(executable: self.linter)
            )
        }
    }
#endif
