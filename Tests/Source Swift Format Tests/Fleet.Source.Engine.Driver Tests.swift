#if Command
    import Source_Measurement
    import Source_Profile
    import Source_Swift_Format
    import Testing

    extension `Source Swift Format Tests` {
        @Suite struct Driver {}

        actor Calls {
            struct Call: Equatable {
                let executable: Swift::String
                let arguments: [Swift::String]
                let directory: Swift::String
                let environment: [Swift::String: Swift::String]
            }

            private(set) var made: [Call] = []

            func add(_ call: Call) { made.append(call) }
        }
    }

    extension `Source Swift Format Tests`.Driver {
        typealias Support = `Source Swift Format Tests`

        static let profile = Fleet.Source.Profile.Engine(
            id: Support.engine,
            executable: "/bin/swift-format",
            tool: .init("tool"),
            environment: ["LANG": "C"],
            artifactKinds: [.swift],
            rules: Support.rules,
            configuration: .init(digest: .init("configuration"), path: "/w/.swift-format")
        )

        static func driver(
            _ calls: Support.Calls,
            lint: Fleet.Source.Engine.Process.Result,
            format: @escaping @Sendable (Swift::String) -> Fleet.Source.Engine.Process.Result = { _ in .init(status: 0, output: "", diagnostics: "") }
        ) -> Fleet.Source.Engine.Driver {
            .format(
                process: .init { executable, arguments, directory, environment in
                    await calls.add(.init(executable: executable, arguments: arguments, directory: directory, environment: environment))
                    return arguments.first == "lint" ? lint : format(arguments.last ?? "")
                }
            )
        }

        static let found = Fleet.Source.Engine.Process.Result(
            status: 1,
            output: "",
            diagnostics: "/w/p/Sources/B.swift:1:1: error: [Spacing] x\n/w/p/Sources/A.swift:1:1: error: [Spacing] x\n/w/p/Sources/A.swift:2:1: error: [Spacing] x"
        )

        @Test(.timeLimit(.minutes(1)))
        func `measuring lints every file once, strictly, with the profile's tool, configuration and environment`() async throws {
            let calls = Support.Calls()
            let driver = Self.driver(calls, lint: Self.found)
            let measurement = await driver.measure(try Support.subject(), Self.profile)
            #expect(driver.id == Support.engine)
            #expect(measurement.engine == Support.engine)
            #expect(Support.findings(measurement).count == 3)
            #expect(
                await calls.made == [
                    .init(
                        executable: "/bin/swift-format",
                        arguments: ["lint", "--strict", "--configuration", "/w/.swift-format", "/w/p/Sources/A.swift", "/w/p/Sources/B.swift"],
                        directory: "/w/p",
                        environment: ["LANG": "C"]
                    )
                ]
            )
        }

        @Test(.timeLimit(.minutes(1)))
        func `a repair formats each file with a finding once and replaces what the subject held`() async throws {
            let calls = Support.Calls()
            let driver = Self.driver(calls, lint: Self.found) { .init(status: 0, output: "formatted \($0)", diagnostics: "") }
            let subject = try Support.subject(files: ["Sources/A.swift", "Sources/B.swift", "Sources/C.swift"])
            let proposal = await driver.repair(subject, Self.profile)
            #expect(proposal.refusals.isEmpty)
            #expect(
                proposal.edits == [
                    .init(path: "/w/p/Sources/A.swift", expected: "digest of Sources/A.swift", replacement: Swift::Array("formatted /w/p/Sources/A.swift".utf8)),
                    .init(path: "/w/p/Sources/B.swift", expected: "digest of Sources/B.swift", replacement: Swift::Array("formatted /w/p/Sources/B.swift".utf8)),
                ]
            )
            let made = await calls.made
            #expect(made.count == 3)
            #expect(
                made.dropFirst().map(\.arguments) == [
                    ["format", "--configuration", "/w/.swift-format", "/w/p/Sources/A.swift"],
                    ["format", "--configuration", "/w/.swift-format", "/w/p/Sources/B.swift"],
                ]
            )
            #expect(made.allSatisfy { $0.directory == "/w/p" && $0.environment == ["LANG": "C"] })
        }

        @Test(.timeLimit(.minutes(1)))
        func `a file the formatter fails on is refused with what it said, and the others are repaired`() async throws {
            let driver = Self.driver(.init(), lint: Self.found) { file in
                file.hasSuffix("A.swift") ? .init(status: 1, output: "half", diagnostics: "") : .init(status: 0, output: "whole", diagnostics: "")
            }
            let failed = await driver.repair(try Support.subject(), Self.profile)
            #expect(failed.edits.map(\.path) == ["/w/p/Sources/B.swift"])
            #expect(failed.refusals == [.init(code: "status 1", detail: "/w/p/Sources/A.swift")])

            let warned = await Self.driver(.init(), lint: Self.found) { _ in .init(status: 0, output: "x", diagnostics: "odd") }
                .repair(try Support.subject(), Self.profile)
            #expect(warned.edits.isEmpty)
            #expect(warned.refusals.map(\.description) == ["status 0; stderr: odd: /w/p/Sources/A.swift", "status 0; stderr: odd: /w/p/Sources/B.swift"])
        }

        @Test(.timeLimit(.minutes(1)), arguments: [Swift::Int32(0), 3])
        func `a clean run and a failed run ask for no repair`(status: Swift::Int32) async throws {
            let calls = Support.Calls()
            let proposal = await Self.driver(calls, lint: .init(status: status, output: "", diagnostics: "")).repair(try Support.subject(), Self.profile)
            #expect(proposal.edits.isEmpty)
            #expect(proposal.refusals.isEmpty)
            #expect(await calls.made.count == 1)
        }
    }
#endif
