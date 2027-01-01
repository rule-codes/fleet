#if Command
    package import Command
    import IETF_RFC_3986
    import NIST_FIPS_180
    import Console
    import File_System
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_Composition
    import Fleet_Shader

    extension Fleet.Application.Sweep {
        // UNFROZEN: the command will gain options.
        @Memberwise
        package struct Server: Sendable, Command::Command.`Protocol` {
            package var repository: Swift.String = ""
            package var product: Swift.String = ""
            package var sdk: Swift.String = ""
            package var bundle: Swift.String = ""
            package var checksum: Swift.String = ""
            package var triple: Swift.String = ""
            package var at: Swift.String = ""
            package var folder: Swift.String = ""
            package var system: Swift.String = ""
            package var keep: Swift.String = "keep"
            package var work: Swift.String = "work"
        }
    }

    extension Fleet.Application.Sweep.Server {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "server",
                abstract: "Build a product with a Swift SDK at the newest head of every package it uses, and name the packages that fail.",
                discussion: """
                    The head of --repository is cloned into <work>/server and built without its pins in release with the \
                    Swift SDK --sdk, which is installed from --bundle with --checksum when <keep>/sdks does not hold it. \
                    SwiftPM's clones are kept in <keep>/swiftpm. --folder builds the package in that folder of the \
                    repository in place of the one at its root, as a product's web client <name>-web is built with the \
                    Embedded WebAssembly SDK. --at builds named packages at named commits. git reads \
                    the private repositories with rule codes sweep credential, so its variables hold the tokens; git's \
                    global configuration is changed to that, so run it in a container. <work>/summary.md says whether the \
                    build is green, else which packages an error names, and the head of each package; <work>/logs has the \
                    logs. The exit status is 0 on a green build, 1 on a red one, 2 when it could not start.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.repository, name: .long(.literal("repository")), placeholder: "owner/name", help: .init(abstract: "The repository of the server."))
                Command::Command.Option(\.product, name: .long(.literal("product")), placeholder: "name", help: .init(abstract: "The product to build."))
                Command::Command.Option(\.sdk, name: .long(.literal("sdk")), placeholder: "name", help: .init(abstract: "The name of the static Linux SDK, which matches the compiler's version."))
                Command::Command.Option(\.bundle, name: .long(.literal("bundle")), placeholder: "address", help: .init(abstract: "The address of the SDK's bundle."))
                Command::Command.Option(\.checksum, name: .long(.literal("checksum")), placeholder: "checksum", help: .init(abstract: "The checksum of the bundle."))
                Command::Command.Option(\.triple, name: .long(.literal("triple")), placeholder: "triple", help: .init(abstract: "The triple to build for."))
                Command::Command.Option(\.at, name: .long(.literal("at")), placeholder: "package@commit ...", help: .init(abstract: "Commits in place of the newest heads, separated by spaces."))
                Command::Command.Option(
                    \.folder,
                    name: .long(.literal("folder")),
                    placeholder: "name",
                    help: .init(abstract: "The folder of the repository that holds the package (default: its root).")
                )
                Command::Command.Option(\.system, name: .long(.literal("build-system")), placeholder: "name", help: .init(abstract: "SwiftPM's build system (default: SwiftPM's own)."))
                Command::Command.Option(\.keep, name: .long(.literal("keep")), placeholder: "directory", help: .init(abstract: "The folder kept between runs (default: keep)."))
                Command::Command.Option(\.work, name: .long(.literal("work")), placeholder: "directory", help: .init(abstract: "The folder of the build, its logs and its summary (default: work)."))
            }
        }

        package static func failed(_ errors: [Swift.String], product: Swift.String) -> [Swift.String] {
            let names = errors.map { error in
                for folder in [".build/checkouts/", "Packages/"] where error.hasPrefix(folder) {
                    return Swift.String(error.dropFirst(folder.count).prefix { $0 != "/" })
                }
                return product
            }
            return Swift.Set(names).sorted()
        }

        package func summary(isGreen: Swift.Bool, server: Swift.String, errors: [Swift.String], heads: [(name: Swift.String, head: Swift.String)]) -> Swift.String {
            var lines = ["## \(product) of \(repository) for \(triple) (\(sdk))", "", "\(repository) at \(server).", ""]
            if isGreen {
                lines.append("Green.")
            } else {
                let failed = Self.failed(errors, product: product)
                lines.append("Red. Packages that fail:")
                lines += failed.isEmpty ? ["- none named in an error; see the log"] : failed.map { "- \($0)" }
                lines += ["", "```"] + errors.prefix(40) + ["```"]
            }
            lines += ["", "<details><summary>Heads built</summary>", "", "| Package | Revision |", "|---|---|"]
            lines += heads.map { "| \($0.name) | \($0.head) |" } + ["</details>"]
            return lines.joined(separator: "\n") + "\n"
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            do throws(Fleet::Fleet.Error) {
                guard ![repository, product, sdk, bundle, checksum, triple].contains("") else {
                    throw .configuration("--repository, --product, --sdk, --bundle, --checksum and --triple are needed")
                }
                Process.Exit.normal(try await build() ? 0 : 1)
            } catch {
                Console.Output.error("rule codes sweep server: \(error)\n")
                Process.Exit.normal(2)
            }
        }

        private func build() async throws(Fleet::Fleet.Error) -> Swift.Bool {
            let work = try Fleet.Application.Sweep.Part.absolute(self.work)
            let keep = try Fleet.Application.Sweep.Part.absolute(self.keep)
            for folder in ["\(work)/logs", "\(keep)/sdks", "\(keep)/swiftpm"] { try Fleet.Application.Compose.make(folder) }
            let server = "\(work)/server"
            Fleet.Application.Sweep.remove(server)
            var log = Fleet.Application.Sweep.Macos.Log(work: work)
            let rule = try Fleet.Application.Conformances.absolute("/proc/self/exe")
            try await Self.need(["git", "config", "--global", "credential.helper", "!'\(rule)' codes sweep credential"], &log)
            try await Self.need(["git", "config", "--global", "credential.useHttpPath", "true"], &log)
            try await Self.need(["git", "clone", "--depth", "1", "https://github.com/\(repository)", server], &log)
            try await Self.need(["swift", "--version"], &log)
            let archived = Swift.String(bundle.split(separator: "/").last ?? "")
            let bundled = archived.hasSuffix(".tar.gz") ? Swift.String(archived.dropLast(".tar.gz".count)) : archived
            var kept = false
            for name in ["\(sdk).artifactbundle", bundled] where !kept {
                kept = File(try Fleet.Application.Compose.path("\(keep)/sdks/\(name)")).stat.isDirectory
            }
            if !kept {
                guard let digest = NIST.FIPS.`180`.Digest(hex: checksum) else { throw .configuration("--checksum \(checksum) is no digest") }
                let url = try Fleet::Fleet.Error.configuring("--bundle \(bundle) is no URI") { () throws(IETF.RFC.`3986`.Error) in
                    try IETF.RFC.`3986`.URI(bundle)
                }
                let archive = Fleet::Fleet.Shader.SDK(url: url, checksum: digest, archive: "\(work)/sdk.tar.gz")
                try await Self.need(archive.download, &log)
                let before = log.text.count
                try await Self.need(["swift"] + archive.measurement, &log)
                if let refusal = archive.refusal(of: Swift.String(log.text.dropFirst(before))) { throw .process(refusal) }
                try await Self.need(["swift"] + archive.installation + ["--swift-sdks-path", "\(keep)/sdks"], &log)
                Fleet.Application.Sweep.remove(archive.archive)
            }
            let package = folder.isEmpty ? server : "\(server)/\(folder)"
            Fleet.Application.Sweep.remove("\(package)/Package.resolved")
            try await Self.need(["swift", "package", "resolve", "--cache-path", "\(keep)/swiftpm"], in: package, &log)
            for pin in at.split(separator: " ") {
                let parts = pin.split(separator: "@", maxSplits: 1).map(Swift.String.init)
                guard parts.count == 2 else { throw .configuration("--at \(pin) is not package@commit") }
                try await Self.need(["swift", "package", "edit", parts[0], "--revision", parts[1]], in: package, &log)
            }
            var heads: [(name: Swift.String, head: Swift.String)] = []
            for folder in ["\(package)/.build/checkouts", "\(package)/Packages"] {
                guard File(try Fleet.Application.Compose.path(folder)).stat.isDirectory else { continue }
                for name in try Fleet.Application.Sweep.Graph.entries(of: folder).sorted() {
                    heads.append((name, try await Self.head(of: "\(folder)/\(name)")))
                }
            }
            let chosen = system.isEmpty ? [] : ["--build-system", system]
            let flags = ["-c", "release", "--swift-sdk", triple, "--swift-sdks-path", "\(keep)/sdks", "--cache-path", "\(keep)/swiftpm"] + chosen
            let before = log.text.count
            let code = try await log.run(["swift", "build"] + flags + ["--product", product], in: package)
            let text = Fleet::Fleet.Composition.Log.plain(Swift.String(log.text.dropFirst(before)))
            print(text)
            let errors = code == 0 ? [] : Fleet.Application.Sweep.Macos.errors(of: text, under: package)
            let summary = summary(isGreen: code == 0, server: try await Self.head(of: server), errors: errors, heads: heads)
            try Fleet.Application.Compose.write(summary, at: "\(work)/summary.md")
            for name in Self.failed(errors, product: product) { print("::error title=\(triple)::\(name) does not build for \(triple)") }
            return code == 0
        }

        private static func head(of folder: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String {
            Fleet.Application.Sweep.Build.word(try await Fleet.Application.Sweep.Lint.run(["git", "-C", folder, "rev-parse", "--short", "HEAD"]).out)
        }

        private static func need(
            _ program: [Swift.String],
            in directory: Swift.String? = nil,
            _ log: inout Fleet.Application.Sweep.Macos.Log
        ) async throws(Fleet::Fleet.Error) {
            let before = log.text.count
            let code = try await log.run(program, in: directory)
            let text = Swift.String(log.text.dropFirst(before).suffix(4000))
            print(text)
            guard code == 0 else { throw .process("\(program.prefix(3).joined(separator: " ")) ended with \(code)") }
        }
    }
#endif
