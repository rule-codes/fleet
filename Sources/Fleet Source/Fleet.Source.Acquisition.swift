#if Command
    import Environment
    import File_System
    package import Fleet
    import Fleet_Source_Policy
    package import Source_Profile
    import Version

    extension Fleet.Source {
        package struct Acquisition: Sendable {
            let process: Fleet::Fleet.Source.Engine.Process
            let search: [Swift.String]
            let applications: File.Directory

            package init(process: Fleet::Fleet.Source.Engine.Process) {
                self.init(
                    process: process,
                    search: [Environment.read("PATH")].compactMap(\.self).flatMap { $0.split(separator: ":").map(Swift.String.init) }
                )
            }

            init(
                process: Fleet::Fleet.Source.Engine.Process,
                search: [Swift.String],
                applications: File.Directory = File.Directory("/Applications")
            ) {
                self.process = process
                self.search = search
                self.applications = applications
            }
        }
    }

    extension Fleet.Source.Acquisition {
        func snapshot(
            executable path: File.Path,
            name: Swift.String,
            into directory: File.Directory
        ) async throws(Fleet.Error) -> (
            file: File,
            digest: Fleet::Fleet.Source.Profile.Digest
        ) {
            let source = File(path)
            guard source.stat.isFile, !source.stat.isSymlink else {
                throw .configuration("local source tool is not a regular file")
            }
            #if !os(Windows)
                let permissions = try Fleet.Error.naming("cannot inspect local source tool permissions") { () throws(Kernel.File.Stats.Error) in
                    try source.stat.permissions
                }
                let executing: [File.System.Metadata.Permissions] = [.owner.execute, .group.execute, .other.execute]
                guard executing.contains(where: permissions.contains) else {
                    throw .configuration("local source tool is not executable")
                }
            #endif

            let digest = try Fleet.Source.Application.digest(file: source.path)
            let destination = directory[file: try Self.component("\(name)-local-\(digest.hex)")]
            if Fleet.Source.Application.matches(file: destination.path, digest: digest) {
                try Self.permissions(executable: true, file: destination)
                return (destination, digest)
            }
            let file = try await staged(name, as: destination, expecting: digest, executable: true, in: directory) { staging throws(Fleet.Error) in
                try Fleet.Error.naming("cannot snapshot local source tool") { () throws(File.System.Copy.Error) in
                    try File.System.Copy.copy(from: source.path, to: staging.path)
                }
            }
            return (file, digest)
        }

        func acquire(
            _ asset: Fleet.Source.Policy.Asset,
            executable: Swift.Bool,
            xcodeApplication: Swift.String? = nil,
            into directory: File.Directory
        ) async throws(Fleet.Error) -> File {
            let destination = directory[file: try Self.component(asset.name)]
            if case .xcode(let application, let version, let member) = asset.origin {
                return try await staged(asset.name, as: destination, expecting: asset.digest, executable: executable, in: directory) { staging throws(Fleet.Error) in
                    try await copyXcode(
                        application: xcodeApplication ?? application,
                        version: .init(version),
                        member: member,
                        to: staging,
                        under: directory
                    )
                }
            }
            guard xcodeApplication == nil else {
                throw .configuration("Xcode selection supplied for \(asset.name), which is no Xcode source asset")
            }
            if case .toolchain(let release, let distribution, let tool) = asset.origin {
                return try locate(asset, release: release, distribution: distribution, executable: tool)
            }
            if Fleet.Source.Application.matches(file: destination.path, digest: asset.digest) {
                try Self.permissions(executable: executable, file: destination)
                return destination
            }
            return try await staged(asset.name, as: destination, expecting: asset.digest, executable: executable, in: directory) { staging throws(Fleet.Error) in
                if case .release(let base) = asset.origin {
                    try await download(asset.name, base: base, to: staging, under: directory)
                }
                if case .releaseArchive(let base, let archive, let digest, let member) = asset.origin {
                    try await extract(member, of: archive, base: base, digest: digest, to: staging, under: directory)
                }
            }
        }

        private func staged(
            _ name: Swift.String,
            as destination: File,
            expecting digest: Fleet::Fleet.Source.Profile.Digest,
            executable: Swift.Bool,
            in directory: File.Directory,
            fill: (File) async throws(Fleet.Error) -> Swift.Void
        ) async throws(Fleet.Error) -> File {
            let staging = try Self.staging(for: destination, in: directory)
            defer { Self.discard(staging.path) }
            try await fill(staging)
            try Self.publish(staging, as: destination, expecting: digest, named: name, executable: executable)
            return destination
        }

        static func staging(for destination: File, in directory: File.Directory) throws(Fleet.Error) -> File {
            try Fleet.Error.naming("cannot create source asset directory \(directory)") { () throws(File.System.Create.Directory.Error) in
                try directory.create.recursive()
            }
            return File(try sibling(of: destination, prefix: ".source-asset-"))
        }

        private static func sibling(of file: File, prefix: Swift.String) throws(Fleet.Error) -> File.Path {
            try Fleet.Error.naming("cannot allocate a staging path beside \(file)") { () throws(File.Path.Temporary.Error) in
                try File.Path.Temporary.sibling(of: file.path, prefix: prefix, suffix: ".staging")
            }
        }

        static func publish(
            _ staging: File,
            as destination: File,
            expecting digest: Fleet::Fleet.Source.Profile.Digest,
            named name: Swift.String,
            executable: Swift.Bool
        ) throws(Fleet.Error) {
            let actual = try Fleet.Source.Application.hash(file: staging.path)
            guard actual == digest else {
                throw .configuration("source asset \(name) hashes to \(actual.hex), expected \(digest.hex)")
            }
            try permissions(executable: executable, file: staging)
            try Fleet.Error.naming("cannot publish verified source asset \(destination)") { () throws(File.System.Move.Error) in
                try File.System.Move.move(from: staging.path, to: destination.path, options: .init(overwrite: true))
            }
        }

        static func discard(_ path: File.Path) {
            do throws(File.System.Delete.Error) { try File.System.Delete.delete(at: path, contents: .deleted) } catch {}
        }
    }

    extension Fleet.Source.Acquisition {
        func locate(
            _ asset: Fleet.Source.Policy.Asset,
            release: Swift.String,
            distribution: Swift.String,
            executable: Swift.String
        ) throws(Fleet.Error) -> File {
            let component = try Self.component(executable)
            let pinned = "the source policy pins \(asset.digest.hex), the \(executable) of \(release) for \(distribution) from swift.org"
            for entry in search {
                guard let directory = File.Path(checking: entry), directory.isAbsolute else { continue }
                let candidate = File.Directory(directory)[file: component]
                guard candidate.stat.isFile else { continue }
                let resolved = try Fleet.Error.naming("cannot resolve \(candidate)") { () throws(File.System.Canonical.Error) in
                    File(try File.System.Canonical.resolve(candidate.path))
                }
                let actual = try Fleet.Source.Application.digest(file: resolved.path)
                guard actual == asset.digest else {
                    throw .configuration(
                        "\(executable) on PATH at \(resolved) hashes to \(actual.hex); \(pinned). "
                            + "Install that toolchain and put its usr/bin first on PATH."
                    )
                }
                return resolved
            }
            throw .configuration(
                "no \(executable) on PATH; \(pinned). Install that toolchain and put its usr/bin on PATH."
            )
        }

        static func unarchive(
            _ archive: Swift.String,
            member: Swift.String,
            into directory: File.Directory
        ) -> (executable: Swift.String, arguments: [Swift.String]) {
            #if os(macOS)
                ("/usr/bin/ditto", ["-x", "-k", archive, directory.description])
            #else
                ("/usr/bin/unzip", ["-q", "-o", archive, member, "-d", directory.description])
            #endif
        }

        private func extract(
            _ member: Swift.String,
            of archive: Swift.String,
            base: Swift.String,
            digest: Fleet::Fleet.Source.Profile.Digest,
            to destination: File,
            under directory: File.Directory
        ) async throws(Fleet.Error) {
            let memberName = try Self.component(member)
            let archiveName = try Self.component(archive)
            let temporary = File.Directory(try Self.sibling(of: destination, prefix: ".source-archive-"))
            let extracted = temporary[directory: File.Path.Component(unchecked: "contents")]
            try Fleet.Error.naming("cannot create source archive directory \(extracted)") { () throws(File.System.Create.Directory.Error) in
                try extracted.create.recursive()
            }
            defer { Self.discard(temporary.path) }
            let file = temporary[file: archiveName]
            try await download(archive, base: base, to: file, under: directory)
            let actual = try Fleet.Source.Application.hash(file: file.path)
            guard actual == digest else {
                throw .configuration("source archive \(archive) hashes to \(actual.hex), expected \(digest.hex)")
            }
            let unarchive = Self.unarchive(file.description, member: member, into: extracted)
            let result = await process.run(
                unarchive.executable,
                unarchive.arguments,
                directory.description,
                [:]
            )
            let source = extracted[file: memberName]
            guard result.status == 0, source.stat.isFile else {
                throw .process("cannot extract \(member) from source archive \(archive): \(result.diagnostics)")
            }
            try Fleet.Error.naming("cannot stage source archive member \(member)") { () throws(File.System.Copy.Error) in
                try File.System.Copy.copy(from: source.path, to: destination.path)
            }
        }

        private func download(
            _ name: Swift.String,
            base: Swift.String,
            to destination: File,
            under directory: File.Directory
        ) async throws(Fleet.Error) {
            guard base.hasPrefix("https://"), !base.hasSuffix("/") else {
                throw .configuration("source asset release origin is not canonical: \(base)")
            }
            let result = await process.run(
                "/usr/bin/curl",
                [
                    "--fail", "--silent", "--show-error", "--location", "--retry", "10",
                    "--retry-max-time", "600", "--output", destination.description, "\(base)/\(name)",
                ],
                directory.description,
                [:]
            )
            guard result.status == 0, destination.stat.isFile else {
                throw .process("cannot acquire source asset \(name): \(result.diagnostics)")
            }
        }

        private func copyXcode(
            application: Swift.String,
            version: Version.Opaque,
            member: Swift.String,
            to destination: File,
            under directory: File.Directory
        ) async throws(Fleet.Error) {
            guard application.hasPrefix("\(applications)/"), application.hasSuffix(".app"),
                !member.hasPrefix("/"), !member.split(separator: "/").contains(".."),
                let path = Self.path(of: member, in: application)
            else { throw .configuration("invalid pinned Xcode source asset path") }
            let observed = try await readPlist(
                key: "CFBundleShortVersionString",
                plist: "\(application)/Contents/version.plist",
                under: directory
            )
            guard observed == version.value else {
                throw .configuration(
                    "pinned Xcode identity mismatch for CFBundleShortVersionString: expected \(version), observed \(observed)"
                )
            }
            let source = File(path)
            guard source.stat.isFile else {
                throw .configuration("pinned Xcode source asset is missing: \(source)")
            }
            try Fleet.Error.naming("cannot stage pinned Xcode source asset \(source)") { () throws(File.System.Copy.Error) in
                try File.System.Copy.copy(from: source.path, to: destination.path)
            }
        }

        func application(
            for asset: Fleet.Source.Policy.Asset,
            given: Swift.String?,
            under directory: File.Directory
        ) async throws(Fleet.Error) -> Swift.String? {
            guard case .xcode(let pinned, _, let member) = asset.origin, given == nil else { return given }
            if Self.file(of: member, in: pinned) != nil { return nil }
            let listing = await process.run("/bin/ls", ["-1", applications.description], directory.description, [:])
            guard listing.status == 0 else { return nil }
            for name in listing.output.split(separator: "\n") where name.hasPrefix("Xcode") && name.hasSuffix(".app") {
                let candidate = "\(applications)/\(name)"
                guard let file = Self.file(of: member, in: candidate) else { continue }
                if try Fleet.Source.Application.digest(file: file) == asset.digest { return candidate }
            }
            return nil
        }

        private static func path(of member: Swift.String, in application: Swift.String) -> File.Path? {
            File.Path(checking: "\(application)/\(member)")
        }

        private static func file(of member: Swift.String, in application: Swift.String) -> File.Path? {
            path(of: member, in: application).flatMap { File($0).stat.isFile ? $0 : nil }
        }

        func observedXcodeBuild(
            of asset: Fleet.Source.Policy.Asset,
            xcodeApplication: Swift.String? = nil,
            under directory: File.Directory
        ) async throws(Fleet.Error) -> Swift.String? {
            guard case .xcode(let application, _, _) = asset.origin else { return nil }
            return try await readPlist(
                key: "ProductBuildVersion",
                plist: "\(xcodeApplication ?? application)/Contents/version.plist",
                under: directory
            )
        }

        private func readPlist(
            key: Swift.String,
            plist: Swift.String,
            under directory: File.Directory
        ) async throws(Fleet.Error) -> Swift.String {
            let result = await process.run(
                "/usr/bin/plutil",
                ["-extract", key, "raw", "-o", "-", plist],
                directory.description,
                [:]
            )
            guard result.status == 0 else {
                throw .configuration(
                    "cannot read pinned Xcode identity \(key): plutil exited \(result.status): \(result.diagnostics)"
                )
            }
            let values = result.output.split(whereSeparator: \.isWhitespace)
            guard values.count == 1 else {
                throw .configuration(
                    "cannot read pinned Xcode identity \(key): expected one value, observed \(values.count)"
                )
            }
            return Swift.String(values[0])
        }

        static func component(
            _ name: Swift.String
        ) throws(Fleet.Error)
            -> File.Path.Component
        {
            guard !name.isEmpty, !name.contains("/"), name != ".", name != ".." else {
                throw .configuration("invalid source asset name \(name)")
            }
            return try Fleet.Error.naming("invalid source asset name \(name)", as: Fleet.Error.configuration) { () throws(File.Path.Component.Error) in
                try .init(name)
            }
        }

        static func permissions(executable: Swift.Bool, file: File) throws(Fleet.Error) {
            let permissions: File.System.Metadata.Permissions = executable ? .executable : .default.file
            try Fleet.Error.naming("cannot set source asset permissions for \(file)") { () throws(File.System.Metadata.Permissions.Error) in
                try File.System.Metadata.Permissions.set(permissions, at: file.path)
            }
        }
    }
#endif
