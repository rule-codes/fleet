#if Command
    import File_System
    import Fleet
    import Fleet_Source_Policy
    import Source_Profile
    import Synchronization
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Source

    @Suite(.tested, .hang)
    struct `Fleet.Source.Acquisition.acquire Tests` {
        typealias Acquisition = Fleet.Source.Acquisition
        typealias Asset = Fleet.Source.Policy.Asset
        typealias Process = Fleet.Source.Engine.Process

        static let base = "https://example.org/1.0"

        static let idle = Process { executable, _, _, _ in .init(status: 127, output: "", diagnostics: "\(executable) is not expected") }

        static func serving(_ contents: [Swift.String: Swift.String], status: Swift.Int32 = 0) -> Process {
            .init { executable, arguments, _, _ in
                if executable == "/usr/bin/curl", let to = arguments.firstIndex(of: "--output"), let address = arguments.last {
                    if let text = contents[address] { Fixture.createFile(arguments[to + 1], contents: Swift.Array(text.utf8)) }
                    return .init(status: status, output: "", diagnostics: "curl said so")
                }
                guard let archive = arguments.first(where: { $0.hasSuffix(".zip") }), let folder = arguments.last else {
                    return .init(status: 64, output: "", diagnostics: "unexpected \(executable)")
                }
                let member = Fixture.readBytesIfPresent(archive)
                if let text = contents["member"] { Fixture.createFile("\(folder)/tool", contents: Swift.Array(text.utf8)) }
                return .init(status: member == nil ? 9 : status, output: "", diagnostics: "unzip said so")
            }
        }

        static func release(_ digest: Fleet.Source.Profile.Digest, base: Swift.String = base, name: Swift.String = "tool") -> Asset {
            .init(name: name, digest: digest, origin: .release(base: base))
        }

        static func archive(
            _ digest: Fleet.Source.Profile.Digest,
            of archive: Swift.String = "tool.zip",
            hashing: Fleet.Source.Profile.Digest,
            member: Swift.String = "tool"
        ) -> Asset {
            .init(name: "tool", digest: digest, origin: .releaseArchive(base: base, archive: archive, digest: hashing, member: member))
        }

        @Test(arguments: [true, false])
        func `a release asset is downloaded once, checked, and gets the permissions it needs`(executable: Swift.Bool) async throws {
            let folder = try Folder()
            let asset = Self.release(try folder.digest("a tool"))
            let first = try await Acquisition(process: Self.serving(["\(Self.base)/tool": "a tool"]), search: [])
                .acquire(asset, executable: executable, into: folder.directory)
            #expect(first.description == "\(folder.path)/tool")
            #expect(folder.text("tool") == "a tool")
            let wanted = executable ? 0o755 : 0o644
            #if !os(Windows)
                #expect(try Fixture.posixPermissions(first.description) == wanted)
            #endif
            try Fixture.setPermissions(first.description, posix: 0o600)
            let again = try await Acquisition(process: Self.idle, search: []).acquire(asset, executable: executable, into: folder.directory)
            #expect(again == first)
            #if !os(Windows)
                #expect(try Fixture.posixPermissions(first.description) == wanted)
            #endif
            #expect(try folder.names == ["digest of", "tool"])
        }

        @Test
        func `a release asset takes the place of a file with another digest`() async throws {
            let folder = try Folder()
            try folder.write("an old tool", to: "tool")
            _ = try await Acquisition(process: Self.serving(["\(Self.base)/tool": "a tool"]), search: [])
                .acquire(Self.release(try folder.digest("a tool")), executable: true, into: folder.directory)
            #expect(folder.text("tool") == "a tool")
        }

        @Test
        func `a release asset is refused by its address, its download and its digest, and leaves nothing behind`() async throws {
            let folder = try Folder()
            let digest = try folder.digest("a tool")
            let served = ["\(Self.base)/tool": "another tool"]
            func refusal(_ asset: Asset, _ process: Process) async -> Swift.String {
                await Folder.message { () async throws(Fleet.Error) in
                    _ = try await Acquisition(process: process, search: []).acquire(asset, executable: true, into: folder.directory)
                }
            }
            #expect(await refusal(Self.release(digest, base: "http://example.org"), Self.serving(served)) == "source asset release origin is not canonical: http://example.org")
            #expect(await refusal(Self.release(digest, base: "https://a/"), Self.serving(served)) == "source asset release origin is not canonical: https://a/")
            #expect(await refusal(Self.release(digest), Self.serving(served, status: 22)) == "cannot acquire source asset tool: curl said so")
            #expect(await refusal(Self.release(digest), Self.serving([:])) == "cannot acquire source asset tool: curl said so")
            let other = try folder.digest("another tool")
            #expect(await refusal(Self.release(digest), Self.serving(served)) == "source asset tool hashes to \(other.hex), expected \(digest.hex)")
            #expect(try folder.names == ["digest of"])
        }

        @Test
        func `an Xcode selection is refused for an asset that is not from Xcode`() async throws {
            let folder = try Folder()
            let asset = Self.release(try folder.digest("a tool"))
            let message = await Folder.message { () async throws(Fleet.Error) in
                _ = try await Acquisition(process: Self.idle, search: [])
                    .acquire(asset, executable: true, xcodeApplication: "/Applications/Xcode.app", into: folder.directory)
            }
            #expect(message == "Xcode selection supplied for tool, which is no Xcode source asset")
        }

        @Test
        func `an archive's member is taken out of it, and only the member stays`() async throws {
            let folder = try Folder()
            let asset = Self.archive(try folder.digest("a tool"), hashing: try folder.digest("an archive"))
            let tool = try await Acquisition(process: Self.serving(["\(Self.base)/tool.zip": "an archive", "member": "a tool"]), search: [])
                .acquire(asset, executable: true, into: folder.directory)
            #expect(tool.description == "\(folder.path)/tool")
            #expect(folder.text("tool") == "a tool")
            #expect(try folder.names == ["digest of", "tool"])
        }

        @Test
        func `an archive is refused by its names, its digest and what it holds, and leaves nothing behind`() async throws {
            let folder = try Folder()
            let tool = try folder.digest("a tool")
            let digest = try folder.digest("an archive")
            func refusal(_ asset: Asset, member: Swift.String? = "a tool", status: Swift.Int32 = 0) async -> Swift.String {
                var contents = ["\(Self.base)/tool.zip": "an archive"]
                contents["member"] = member
                let process = Self.serving(contents)
                let failing = Process { executable, arguments, directory, environment in
                    let result = await process.run(executable, arguments, directory, environment)
                    return executable == "/usr/bin/curl" ? result : .init(status: status, output: "", diagnostics: result.diagnostics)
                }
                return await Folder.message { () async throws(Fleet.Error) in
                    _ = try await Acquisition(process: failing, search: []).acquire(asset, executable: true, into: folder.directory)
                }
            }
            #expect(await refusal(Self.archive(tool, of: "a/tool.zip", hashing: digest)) == "invalid source asset name a/tool.zip")
            #expect(await refusal(Self.archive(tool, hashing: digest, member: "")) == "invalid source asset name ")
            #expect(await refusal(Self.archive(tool, hashing: tool)) == "source archive tool.zip hashes to \(digest.hex), expected \(tool.hex)")
            #expect(await refusal(Self.archive(tool, hashing: digest), status: 9) == "cannot extract tool from source archive tool.zip: unzip said so")
            #expect(await refusal(Self.archive(tool, hashing: digest), member: nil) == "cannot extract tool from source archive tool.zip: unzip said so")
            #expect(try folder.names == ["digest of"])
        }

        static func plist(version: Swift.String, build: Swift.String = "27B52") -> Process {
            .init { executable, arguments, _, _ in
                #expect(executable == "/usr/bin/plutil")
                return .init(status: 0, output: (arguments.contains("ProductBuildVersion") ? build : version) + "\n", diagnostics: "")
            }
        }

        static func xcode(_ digest: Fleet.Source.Profile.Digest, in application: Swift.String, at path: Swift.String = "bin/tool") -> Asset {
            .init(name: "tool", digest: digest, origin: .xcode(application: application, version: "27.2", relativePath: path))
        }

        @Test
        func `an Xcode asset is copied out of the pinned application, or out of the selected one`() async throws {
            let folder = try Folder()
            let digest = try folder.digest("a tool")
            try folder.write("a tool", to: "Pinned.app/bin/tool")
            try folder.write("a tool", to: "Selected.app/bin/tool")
            let acquisition = Acquisition(process: Self.plist(version: "27.2"), search: [], applications: folder.directory)
            let tools = File.Directory("\(folder.path)/tools")
            let tool = try await acquisition.acquire(Self.xcode(digest, in: "\(folder.path)/Pinned.app"), executable: true, into: tools)
            #expect(folder.text("tools/tool") == "a tool")
            try Fixture.remove(tool.description)
            let absent = Self.xcode(digest, in: "\(folder.path)/Absent.app")
            _ = try await acquisition.acquire(absent, executable: true, xcodeApplication: "\(folder.path)/Selected.app", into: tools)
            #expect(folder.text("tools/tool") == "a tool")
            let message = await Folder.message { () async throws(Fleet.Error) in _ = try await acquisition.acquire(absent, executable: true, into: tools) }
            #expect(message == "pinned Xcode source asset is missing: \(folder.path)/Absent.app/bin/tool")
        }

        @Test
        func `an Xcode asset outside the applications, outside its application or of an unreadable version is refused`() async throws {
            let folder = try Folder()
            let digest = try folder.digest("a tool")
            func refusal(_ asset: Asset, version: Swift.String = "27.2") async -> Swift.String {
                await Folder.message { () async throws(Fleet.Error) in
                    _ = try await Acquisition(process: Self.plist(version: version), search: [], applications: folder.directory)
                        .acquire(asset, executable: true, into: folder.directory)
                }
            }
            let pinned = "\(folder.path)/Pinned.app"
            let refused = [
                Self.xcode(digest, in: "/elsewhere/Pinned.app"), Self.xcode(digest, in: "\(folder.path)/Pinned"),
                Self.xcode(digest, in: pinned, at: "/bin/tool"), Self.xcode(digest, in: pinned, at: "bin/../../tool"),
                Self.xcode(digest, in: pinned, at: "bin/\u{0}tool"),
            ]
            for asset in refused { #expect(await refusal(asset) == "invalid pinned Xcode source asset path") }
            #expect(
                await refusal(Self.xcode(digest, in: pinned), version: "27.2 or so")
                    == "cannot read pinned Xcode identity CFBundleShortVersionString: expected one value, observed 3"
            )
        }

        @Test
        func `the installed Xcode is asked for only where the pinned one lacks the tool`() async throws {
            let folder = try Folder()
            let digest = try folder.digest("a tool")
            try folder.write("a tool", to: "Pinned.app/bin/tool")
            try folder.write("another tool", to: "Xcode-a.app/bin/tool")
            func application(for asset: Asset, listing: Swift.String?) async throws -> Swift.String? {
                let process = Process { executable, arguments, _, _ in
                    #expect(executable == "/bin/ls" && arguments == ["-1", folder.path])
                    return .init(status: listing == nil ? 2 : 0, output: listing ?? "Xcode-b.app\n", diagnostics: "")
                }
                return try await Acquisition(process: process, search: [], applications: folder.directory)
                    .application(for: asset, given: nil, under: folder.directory)
            }
            let absent = Self.xcode(digest, in: "\(folder.path)/Absent.app")
            #expect(try await application(for: Self.xcode(digest, in: "\(folder.path)/Pinned.app"), listing: "Xcode-b.app\n") == nil)
            #expect(try await application(for: absent, listing: "Xcode-a.app\nXcode-none.app\n") == nil)
            try folder.write("a tool", to: "Xcode-b.app/bin/tool")
            #expect(try await application(for: absent, listing: nil) == nil)
            #expect(try await application(for: absent, listing: "Xcode-b\nPinned.app\n") == nil)
            #expect(try await application(for: absent, listing: "Xcode-none.app\nXcode-a.app\nXcode-b.app\n") == "\(folder.path)/Xcode-b.app")
            #expect(try await application(for: Self.release(digest), listing: "Xcode-b.app\n") == nil)
        }

        @Test
        func `the observed build is that of the selected Xcode, and an asset from elsewhere has none`() async throws {
            let folder = try Folder()
            let digest = try folder.digest("a tool")
            let process = Process { _, arguments, _, _ in
                .init(status: 0, output: arguments.last == "/A/Selected.app/Contents/version.plist" ? "2" : "1", diagnostics: "")
            }
            let acquisition = Acquisition(process: process, search: [])
            let asset = Self.xcode(digest, in: "/A/Pinned.app")
            #expect(try await acquisition.observedXcodeBuild(of: asset, xcodeApplication: "/A/Selected.app", under: folder.directory) == "2")
            #expect(try await acquisition.observedXcodeBuild(of: asset, under: folder.directory) == "1")
            #expect(try await acquisition.observedXcodeBuild(of: Self.release(digest), under: folder.directory) == nil)
        }

        @Test(arguments: ["", "a/b", ".", "..", "a\u{0}b"])
        func `a name that is no single file name is refused`(name: Swift.String) async {
            let message = await Folder.message { () throws(Fleet.Error) in _ = try Acquisition.component(name) }
            #expect(message.hasPrefix("invalid source asset name \(name)"))
        }

        @Test
        func `a file name is taken as it is`() throws {
            #expect("\(try Acquisition.component("tool-1.0"))" == "tool-1.0")
        }

        @Test
        func `a tool's folder that is a file is named`() async throws {
            let folder = try Folder()
            try folder.write("", to: "taken")
            let message = await Folder.message { () throws(Fleet.Error) in
                _ = try Acquisition.staging(for: File("\(folder.path)/taken/tool"), in: File.Directory("\(folder.path)/taken"))
            }
            #expect(message.hasPrefix("cannot create source asset directory \(folder.path)/taken: "))
        }

        #if !os(Windows)
            @Test(arguments: [0o744, 0o654, 0o645])
            func `a local tool that anyone may run is snapshotted, and a second time it is the same file`(posix: Swift.Int) async throws {
                let folder = try Folder()
                let input = try folder.write("a tool", to: "input", posix: posix)
                let tools = File.Directory("\(folder.path)/tools")
                let acquisition = Acquisition(process: Self.idle, search: [])
                let first = try await acquisition.snapshot(executable: "\(input)", name: "tool", into: tools)
                let number = try Fixture.fileNumber(first.file.description)
                try Fixture.setPermissions(first.file.description, posix: 0o600)
                let second = try await acquisition.snapshot(executable: "\(input)", name: "tool", into: tools)
                #expect(second.file == first.file && second.digest == first.digest)
                #expect(try Fixture.fileNumber(first.file.description) == number)
                #expect(try Fixture.posixPermissions(first.file.description) == 0o755)
                #expect(try Fixture.contents(ofDirectory: "\(folder.path)/tools").count == 1)
            }

            @Test
            func `a local tool behind a link is refused`() async throws {
                let folder = try Folder()
                let input = try folder.write("a tool", to: "input", posix: 0o755)
                let link = "\(folder.path)/link"
                #expect(Fixture.link(link, to: input))
                let message = await Folder.message { () async throws(Fleet.Error) in
                    _ = try await Acquisition(process: Self.idle, search: []).snapshot(executable: "\(link)", name: "tool", into: folder.directory)
                }
                #expect(message == "local source tool is not a regular file")
            }
        #endif

        @Test
        func `the search path is that of the environment`() {
            #expect(Acquisition(process: Self.idle).search.contains { $0.hasPrefix("/") && $0.hasSuffix("bin") })
        }

        @Test
        func `an entry of the search path that is no path is passed over`() async throws {
            let folder = try Folder()
            let tool = try folder.write("a tool", to: "bin/tool", posix: 0o755)
            let asset = Asset(name: "tool", digest: try folder.digest("a tool"), origin: .toolchain(release: "r", distribution: "d", executable: "tool"))
            let found = try await Acquisition(process: Self.idle, search: ["", "bin", "\(folder.path)/bin"]).acquire(asset, executable: true, into: folder.directory)
            #expect(found.description == tool)
        }
    }
#endif
