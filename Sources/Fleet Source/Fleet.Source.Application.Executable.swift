#if Command
    package import File_System
    import Git
    import NIST_FIPS_180
    package import Fleet
    import Fleet_Source_Policy
    internal import Fleet_Source_Profile
    package import Source_Profile
    import Source_Repair

    extension Fleet.Source.Application {
        package enum Executable: Sendable, Equatable {
            case published
            case local(executable: Swift.String)
        }

        package func prepare(
            subject: Fleet::Fleet.Source.Subject,
            xcodeApplication: Swift.String? = nil,
            tools: File.Directory? = nil,
            swiftLint: Executable = .published,
            linter: Executable
        ) async throws(Fleet.Error) -> Fleet.Source.Preparation {
            try await prepare(
                subject: subject,
                xcodeApplication: xcodeApplication,
                tools: tools,
                pinned: (
                    swiftFormat: try Self.asset("swift-format", policy: .current),
                    swiftLint: try Self.asset("swiftlint", policy: .current)
                ),
                swiftLint: swiftLint,
                linter: linter
            )
        }

        func prepare(
            subject: Fleet::Fleet.Source.Subject,
            xcodeApplication: Swift.String?,
            tools shared: File.Directory?,
            pinned: (swiftFormat: Fleet.Source.Policy.Asset, swiftLint: Fleet.Source.Policy.Asset),
            swiftLint swiftLintSelection: Executable,
            linter linterSelection: Executable
        ) async throws(Fleet.Error) -> Fleet.Source.Preparation {
            let policy = Fleet.Source.Policy.current
            let directory = try Self.directory(artifactsIn: subject.root)
            try Fleet.Error.naming("cannot create source profile directory \(directory)") { () throws(File.System.Create.Directory.Error) in
                try directory.create.recursive()
            }

            let tools = shared ?? directory[directory: File.Path.Component(unchecked: "tools")]
            Fleet.Source.Digests.shared.keep(in: tools)
            let acquisition = Fleet.Source.Acquisition(process: process)
            let xcode = try await acquisition.application(for: pinned.swiftFormat, given: xcodeApplication, under: tools)
            let swiftFormat = try await acquisition.acquire(
                pinned.swiftFormat,
                executable: true,
                xcodeApplication: xcode,
                into: tools
            )
            let format = Fleet.Source.Preparation.Format(
                executable: swiftFormat.description,
                tool: pinned.swiftFormat.digest,
                xcode: try await acquisition.observedXcodeBuild(of: pinned.swiftFormat, xcodeApplication: xcode, under: tools)
            )
            let lint = try await acquisition.install(swiftLintSelection, named: "swiftlint", published: pinned.swiftLint, into: tools)
            let linter = try await acquisition.install(linterSelection, named: Executable.runner, published: nil, into: tools)
            for document in [policy.format.document, policy.format.repair, policy.lint.document] {
                try Self.render(document, as: document.path.description, in: directory)
            }

            func preparation(_ profiles: [Swift.String: Fleet::Fleet.Source.Profile.Digest]) throws(Fleet.Error) -> Fleet.Source.Preparation {
                .init(
                    policyRevision: policy.revision,
                    binding: .package(try Self.binding(of: subject)),
                    format: format,
                    lint: lint,
                    linter: linter,
                    directory: directory,
                    profiles: profiles,
                    verifiedProfiles: profiles.keys.sorted()
                )
            }
            let unprofiled = try preparation([:])
            var profiles: [Swift.String: Fleet::Fleet.Source.Profile.Digest] = [:]
            for bundle in policy.bundles {
                let artifact = policy.linter(bundle: bundle, rules: bundle.rules)
                let rendered = try Self.render(artifact, as: "\(bundle.token)-\(artifact.path)", in: directory)
                try await Self.verify(
                    profile: rendered.description,
                    bundle: bundle,
                    linterExecutable: linter.executable,
                    directory: directory,
                    environment: Self.runtime(swiftFormat: format.executable),
                    process: process
                )
                profiles[bundle.token] = try Self.digest(of: profile(of: bundle, for: subject, with: unprofiled))
            }
            let prepared = try preparation(profiles)
            let receipt = directory[file: File.Path.Component(unchecked: "receipt.json")]
            let document = try Fleet.Error.naming("the source preparation receipt is not written as JSON") { () throws(JSON.Error) in
                try Fleet.Source.Preparation.serialize(prepared).serialize(keys: .sorted) + "\n"
            }
            try Self.write(document, to: receipt)
            return prepared
        }

        @discardableResult
        private static func render(
            _ document: Fleet.Source.Policy.Document,
            as name: Swift.String,
            in directory: File.Directory
        ) throws(Fleet.Error) -> File {
            let file = directory[file: try Fleet.Source.Acquisition.component(name)]
            try write(document.contents, to: file)
            return file
        }

        private static func write(_ text: Swift.String, to file: File) throws(Fleet.Error) {
            try Fleet.Error.naming("cannot write \(file)") { () throws(File.System.Write.Atomic.Error) in try file.write.atomic(text) }
        }

        static func verify(
            profile: Swift.String,
            bundle: Fleet.Source.Bundle,
            linterExecutable: Swift.String,
            directory: File.Directory,
            environment: [Swift.String: Swift.String] = [:],
            process: Fleet::Fleet.Source.Engine.Process
        ) async throws(Fleet.Error) {
            let result = await process.run(
                linterExecutable,
                ["--profile", profile, directory.description],
                directory.description,
                ["SWIFT_LINTER_BUNDLE": bundle.token].merging(environment, uniquingKeysWith: { bundle, _ in bundle })
            )
            guard result.status == 0 else {
                throw .configuration(
                    "rendered source linter profile for \(bundle.token) is not the pinned "
                        + "engine's baked bundle: \(result.diagnostics)\(result.output)"
                )
            }
        }

        static func asset(
            _ token: Swift.String,
            policy: Fleet.Source.Policy,
            on platform: Fleet.Source.Policy.Platform? = .host
        ) throws(Fleet.Error) -> Fleet.Source.Policy.Asset {
            guard let platform else {
                throw .configuration(
                    "the source policy pins tools for "
                        + Fleet.Source.Policy.Platform.allCases.map(\.token).joined(separator: " and ")
                        + " only"
                )
            }
            guard let engine = policy.engine(.init(token), on: platform) else {
                throw .configuration("source policy must declare exactly one \(platform.token) \(token) engine")
            }
            return engine.executable
        }

        static func runtime(
            swiftFormat executable: Swift.String,
            on platform: Fleet.Source.Policy.Platform? = .host
        ) -> [Swift.String: Swift.String] {
            guard platform == .linuxX86_64 else { return [:] }
            let components = executable.split(separator: "/", omittingEmptySubsequences: false)
            guard components.count > 2, components.dropLast().last == "bin" else { return [:] }
            return [
                "LD_LIBRARY_PATH": components.dropLast(2).joined(separator: "/") + "/lib/swift/linux"
            ]
        }

        func linterEnvironment(swiftFormat executable: Swift.String) -> [Swift.String: Swift.String] {
            var environment = Self.runtime(swiftFormat: executable)
            for (name, value) in standing?.environment ?? [:] { environment[name] = value }
            return environment
        }

        package static func directory(
            artifactsIn packageRoot: Swift.String
        ) throws(Fleet.Error)
            -> File.Directory
        {
            guard let path = File.Path(checking: packageRoot) else {
                throw .configuration("invalid source package path \(packageRoot)")
            }
            let root = File.Directory(path)
            guard root[file: File.Path.Component(unchecked: "Package.swift")].stat.isFile else {
                throw .configuration("source package manifest is missing at \(packageRoot)")
            }
            return root[directory: File.Path.Component(unchecked: ".source")]
        }

        static func digest(
            file path: File.Path
        ) throws(Fleet.Error)
            -> Fleet::Fleet.Source.Profile.Digest
        {
            try Fleet.Source.Digests.shared.digest(of: path) { () throws(Fleet.Error) in try Self.hash(file: path) }
        }

        static func hash(
            file path: File.Path
        ) throws(Fleet.Error)
            -> Fleet::Fleet.Source.Profile.Digest
        {
            let bytes = try Fleet.Error.naming("cannot read source tool \(path)") { () throws(Either<File.System.Read.Full.Error, Never>) in
                try File.System.Read.Full.read(from: path) { span in
                    var result: [Byte] = []
                    result.reserveCapacity(span.count)
                    for index in span.indices { result.append(span[index]) }
                    return result
                }
            }
            return .init(NIST.FIPS.`180`.SHA256.digest(bytes).hex)
        }

        static func matches(
            file path: File.Path,
            digest expected: Fleet::Fleet.Source.Profile.Digest
        ) -> Swift.Bool {
            do throws(Fleet.Error) { return try Self.digest(file: path) == expected } catch {
                return false
            }
        }
    }

    extension Fleet.Source.Acquisition {
        func install(
            _ selection: Fleet.Source.Application.Executable,
            named name: Swift.String,
            published: Fleet.Source.Policy.Asset?,
            into tools: File.Directory
        ) async throws(Fleet.Error) -> Fleet.Source.Preparation.Installation {
            switch selection {
            case .published:
                guard let published else {
                    throw .configuration("the source policy pins no \(name); the rule executable is the runner")
                }
                let file = try await acquire(published, executable: true, into: tools)
                return .init(executable: file.description, tool: .init(origin: .published(asset: published.name), digest: published.digest))

            case .local(let executable):
                guard let path = File.Path(checking: executable) else {
                    throw .configuration("invalid local source tool path")
                }
                let snapshot = try await snapshot(executable: path, name: name, into: tools)
                return .init(executable: snapshot.file.description, tool: .init(origin: .local, digest: snapshot.digest))
            }
        }
    }

    extension Fleet.Source.Application.Executable {

        package static let runner = "swift-linter"
    }
#endif
