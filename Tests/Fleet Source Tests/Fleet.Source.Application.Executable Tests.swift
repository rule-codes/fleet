#if Command
    import File_System
    import Fleet
    import Fleet_Source_Policy
    import JSON
    import Source_Profile
    import Source_Repair
    import Synchronization
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Source

    @Suite(.tested, .hang)
    struct `Fleet.Source.Application.Executable Tests` {
        typealias Application = Fleet.Source.Application
        typealias Policy = Fleet.Source.Policy

        static func refusal(_ body: () async throws -> Swift.Void) async -> Swift.String {
            let error = await #expect(throws: Fleet.Error.self) { try await body() }
            return error?.description ?? ""
        }

        @Test
        func `a preparation holds the pinned tools, the rendered configurations and a receipt of itself`() async throws {
            let prepared = try Prepared()
            let preparation = try await prepared.prepare()
            let source = "\(prepared.root)/.source"
            let policy = Policy.current

            #expect(preparation.directory.description == source)
            #expect(preparation.binding == .package(try prepared.subject().binding))
            #expect(preparation.format.executable == "\(source)/tools/swift-format" && preparation.format.xcode == nil)
            #expect(preparation.format.tool == (try prepared.pinned("swift-format").digest))
            #expect(preparation.lint.executable == "\(source)/tools/swiftlint")
            #expect(preparation.lint.tool.origin == .published(asset: "swiftlint"))
            #expect(preparation.lint.tool.digest == (try prepared.pinned("swiftlint").digest))
            #expect(preparation.linter.tool.origin == .local)
            #expect(preparation.linter.executable == "\(source)/tools/swift-linter-local-\(preparation.linter.tool.digest.hex)")
            #expect(preparation.verifiedProfiles == ["product", "rule"])
            #expect(preparation.profiles.keys.sorted() == ["product", "rule"])
            #expect(prepared.folder.text("package/.source/.swift-format") == policy.format.document.contents)
            #expect(prepared.folder.text("package/.source/.swift-format-repair") == policy.format.repair.contents)
            #expect(prepared.folder.text("package/.source/.swiftlint.yml") == policy.lint.document.contents)
            let receipt = try #require(prepared.folder.text("package/.source/receipt.json"))
            #expect(receipt.hasSuffix("}\n"))
            #expect(try receipt == Fleet.Source.Preparation.serialize(preparation).serialize(keys: .sorted) + "\n")
            #expect(Application.staleness(of: preparation) == nil)
        }

        @Test
        func `each bundle's profile is shown to the runner with its bundle`() async throws {
            let prepared = try Prepared()
            let preparation = try await prepared.prepare()
            let shown = prepared.tools.calls.withLock { $0 }.filter { $0.arguments.first == "--profile" }
            #expect(shown.map(\.executable) == [preparation.linter.executable, preparation.linter.executable])
            #expect(shown.map(\.arguments[1]) == ["rule", "product"].map { "\(prepared.root)/.source/\($0)-source-linter-profile.json" })
            #expect(shown.map { $0.environment["SWIFT_LINTER_BUNDLE"] } == ["rule", "product"])
        }

        @Test
        func `the tools are kept in the shared folder where there is one, and a local SwiftLint is snapshotted there`() async throws {
            let prepared = try Prepared()
            let swiftLint = try prepared.folder.write("a swiftlint", to: "input/swiftlint", posix: 0o755)
            let preparation = try await prepared.prepare(tools: true, swiftLint: .local(executable: swiftLint))
            #expect(preparation.format.executable == "\(prepared.folder.path)/shared/swift-format")
            #expect(preparation.lint.tool.origin == .local)
            #expect(preparation.lint.executable == "\(prepared.folder.path)/shared/swiftlint-local-\(preparation.lint.tool.digest.hex)")
            #expect(!Fixture.exists("\(prepared.root)/.source/tools"))
        }

        @Test
        func `a runner that is not pinned, is no path or refuses a profile ends the preparation`() async throws {
            let prepared = try Prepared()
            #expect(
                await Self.refusal { _ = try await prepared.prepare(linter: .published) }
                    == "the source policy pins no swift-linter; the rule executable is the runner"
            )
            #expect(await Self.refusal { _ = try await prepared.prepare(linter: .local(executable: "")) } == "invalid local source tool path")
            prepared.tools.answers.withLock { $0.profile = 1 }
            #expect(
                await Self.refusal { _ = try await prepared.prepare() }
                    == "rendered source linter profile for rule is not the pinned engine's baked bundle: profile refused, out"
            )
        }

        @Test
        func `with the tools of the policy, a tool that cannot be had ends the preparation`() async throws {
            let prepared = try Prepared()
            let nothing = Fleet.Source.Engine.Process { _, _, _, _ in .init(status: 1, output: "", diagnostics: "") }
            _ = await Self.refusal {
                _ = try await Application(process: nothing).prepare(subject: try prepared.subject(), linter: .local(executable: prepared.linter))
            }
            #expect(!Fixture.exists("\(prepared.root)/.source/receipt.json"))
        }

        @Test
        func `a configuration that cannot be written is named`() async throws {
            let prepared = try Prepared()
            try prepared.folder.write("", to: "package/.source/.swift-format/taken")
            let message = await Self.refusal { _ = try await prepared.prepare() }
            #expect(message.hasPrefix("cannot write \(prepared.root)/.source/.swift-format: "))
        }

        @Test
        func `a folder that is no package has no preparation`() async throws {
            let folder = try Folder()
            #expect(await Folder.message { () throws(Fleet.Error) in _ = try Application.directory(artifactsIn: "") } == "invalid source package path ")
            #expect(
                await Folder.message { () throws(Fleet.Error) in _ = try Application.directory(artifactsIn: folder.path) }
                    == "source package manifest is missing at \(folder.path)"
            )
        }

        @Test
        func `the policy pins one tool for each platform it names, and none for another`() async throws {
            #expect(try Application.asset("swiftlint", policy: .current, on: .macOSARM64).name == "swiftlint")
            #expect(try Application.asset("swift-format", policy: .current, on: .linuxX86_64).name == "swift-format")
            #expect(
                await Folder.message { () throws(Fleet.Error) in _ = try Application.asset("swiftlint", policy: .current, on: nil) }
                    == "the source policy pins tools for linux-x86_64 and macos-arm64 only"
            )
            #expect(
                await Folder.message { () throws(Fleet.Error) in _ = try Application.asset("other", policy: .current, on: .linuxX86_64) }
                    == "source policy must declare exactly one linux-x86_64 other engine"
            )
        }

        @Test
        func `the runner's environment is that of the repository and the runtime of the toolchain`() {
            let standing = Fleet.Repository.Standing(kind: "fork")
            let application = Application(process: Tools().process, standing: standing)
            let environment = application.linterEnvironment(swiftFormat: "/t/usr/bin/swift-format")
            #expect(!standing.environment.isEmpty)
            #expect(environment == standing.environment.merging(Application.runtime(swiftFormat: "/t/usr/bin/swift-format")) { value, _ in value })
            #expect(Application(process: Tools().process).linterEnvironment(swiftFormat: "/swift-format").isEmpty)
        }

        @Test
        func `the digests of a tools folder are read from it`() async throws {
            let prepared = try Prepared()
            let file = File.Path(stringLiteral: try prepared.folder.write("a file", to: "a file"))
            let kept = Swift.String(repeating: "a", count: 64)
            let fingerprint = try #require(Fleet.Source.Digests.fingerprint(file))
            try prepared.folder.write("\(file)\t\(fingerprint)\t\(kept)\n", to: "shared/\(Fleet.Source.Digests.record)")
            _ = try await prepared.prepare(tools: true)
            #expect(try Application.digest(file: file).hex == kept)
        }

        @Test
        func `a tool in a folder that is not under a toolchain needs no runtime of one`() {
            #expect(Application.runtime(swiftFormat: "bin/swift-format", on: .linuxX86_64).isEmpty)
        }

        static let pinnedToolIsHere: Swift.Bool = {
            do throws(Fleet.Error) {
                let asset = try Application.asset("swift-format", policy: .current)
                guard case .toolchain(let release, let distribution, let executable) = asset.origin else { return false }
                _ = try Fleet.Source.Acquisition(process: Tools().process).locate(asset, release: release, distribution: distribution, executable: executable)
                return true
            } catch {
                return false
            }
        }()

        @Test(.enabled(if: pinnedToolIsHere))
        func `with the policy's swift-format on the path, a package is prepared with it`() async throws {
            let prepared = try Prepared()
            let swiftLint = try prepared.folder.write("a swiftlint", to: "input/swiftlint", posix: 0o755)
            let preparation = try await Application(process: prepared.tools.process)
                .prepare(subject: try prepared.subject(), swiftLint: .local(executable: swiftLint), linter: .local(executable: prepared.linter))
            #expect(preparation.format.tool == (try Application.asset("swift-format", policy: .current).digest))
        }

        @Test
        func `the runner is told the bundle of the profile, whatever the environment says`() async throws {
            let tools = Tools()
            try await Application.verify(
                profile: "/p",
                bundle: .product,
                linterExecutable: "/l",
                directory: File.Directory("/w"),
                environment: ["SWIFT_LINTER_BUNDLE": "rule", "OTHER": "kept"],
                process: tools.process
            )
            #expect(tools.calls.withLock { $0.map(\.environment) } == [["SWIFT_LINTER_BUNDLE": "product", "OTHER": "kept"]])
        }

        @Test
        func `a tool that cannot be read has no digest`() async throws {
            let folder = try Folder()
            let absent = "\(folder.path)/absent"
            #expect(!Application.matches(file: "\(absent)", digest: .init("")))
            let message = await Folder.message { () throws(Fleet.Error) in _ = try Application.hash(file: "\(absent)") }
            #expect(message.hasPrefix("cannot read source tool \(absent): "))
        }
    }
#endif
