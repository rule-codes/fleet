#if Command && !os(Windows)
    import File_System
    import Fleet
    import Git
    import Testing

    @testable import Fleet_Shader

    @Suite struct `Fleet.Shader.Package Tests` {
        static let linker =
            "for last; do :; done; printf '\\000asm\\001\\000\\000\\000\\001\\006\\001\\140\\002\\177\\177\\000\\003\\002\\001\\000\\007\\017\\001\\013kernel_fill\\000\\000\\012\\004\\001\\002\\000\\013' > \"$last\""

        static let builder = "mkdir -p .build/wasm32-unknown-wasip1/release/Kit.build"

        static let wgsl = "// rule shader (WGSL): Kit, Kit.kernels\n"

        static func stage(_ files: [Swift.String: Swift.String], swift: Swift.String = builder, linker: Swift.String = linker) throws -> Folder {
            let folder = try Folder([:])
            try folder.write("let package = 1\n", to: "kit/Package.swift")
            try folder.write(".build\n", to: "kit/.gitignore")
            for (name, text) in files { try folder.write(text, to: "kit/\(name)") }
            try folder.tool(
                "swift",
                "case \"$1 $2\" in \"package compute-checksum\") echo \(Fleet.Shader.checksum); exit 0 ;; \"sdk install\") case \"$3\" in https:*) exit 134 ;; esac; exit 0 ;; esac\n\(swift)"
            )
            try folder.tool("curl", "exit 0")
            try folder.tool("wasm-ld", linker)
            try folder.commit("kit")
            return folder
        }

        static func package(_ folder: Folder) -> Fleet.Shader.Package {
            .init(root: File.Path("\(folder.path)/kit"), toolchain: "\(folder.path)/bin", fetcher: "\(folder.path)/bin/curl")
        }

        static func refusal(_ folder: Folder) throws -> Swift.String {
            let package = package(folder)
            do throws(Fleet.Error) {
                _ = try package.generated()
                return "none"
            } catch {
                return "\(error)"
            }
        }

        static func archive(of folder: Folder) -> Swift.String { "\(folder.path)/kit/.build/sdk.tar.gz" }

        static func download(of folder: Folder) -> Swift.String {
            "-sSfL --retry 5 --retry-all-errors --create-dirs -o \(archive(of: folder)) \(Fleet.Shader.download)"
        }

        @Test func `a downloaded SDK with another checksum is not installed`() throws {
            let folder = try Self.stage(["Sources/Kit/A.swift": Self.wgsl])
            try folder.tool("swift", "case \"$1 $2\" in \"package compute-checksum\") echo other ;; esac")
            #expect(try Self.refusal(folder).contains("cannot install \(Fleet.Shader.sdk): \(Fleet.Shader.download) does not have the checksum \(Fleet.Shader.checksum):\nother"))
            #expect(try !folder.read("calls").contains("sdk install"))
        }

        @Test func `each file of a target gets its text from one build, and what is no shader source is passed over`() throws {
            let folder = try Self.stage([
                "Sources/Kit/B.swift": "// rule shader: Kit, Kit.metal\n",
                "Sources/Kit/A.swift": Self.wgsl,
                "Sources/Kit/Kit.swift": "public enum Kit {}\n",
                "Sources/Kit/Gone.swift": Self.wgsl,
                "Sources/Kit/Kit.txt": Self.wgsl,
                "Other/Kit.swift": Self.wgsl,
            ])
            try folder.remove("kit/Sources/Kit/Gone.swift")
            let package = Self.package(folder)
            let stale = try package.generated()
            #expect(stale.map(\.path.description) == ["Sources/Kit/A.swift", "Sources/Kit/B.swift"])
            #expect(stale.map(\.current) == [Self.wgsl, "// rule shader: Kit, Kit.metal\n"])
            #expect(stale.map(\.fresh) == [false, false])
            #expect(stale.first?.wanted.contains("static let kernels: [Swift.String: Swift.String] = [") == true)
            #expect(stale.last?.wanted.contains("static let metal = #\"\"\"") == true)
            for file in stale { try package.write(file) }
            #expect(try folder.read("kit/Sources/Kit/A.swift") == stale.first?.wanted)
            #expect(try package.generated().map(\.fresh) == [true, true])
            #expect(
                try folder.read("calls").split(separator: "\n").map { $0.split(separator: " ").prefix(2).joined(separator: " ") } == [
                    "swift sdk", "curl -sSfL", "swift package", "swift sdk", "swift build", "wasm-ld --no-entry",
                    "swift sdk", "curl -sSfL", "swift package", "swift sdk", "swift build", "wasm-ld --no-entry",
                ]
            )
        }

        @Test func `the SDK of the release is installed only where it is not listed`() throws {
            let missing = try Self.stage(["Sources/Kit/A.swift": Self.wgsl])
            _ = try Self.package(missing).generated()
            #expect(
                try missing.read("calls")
                    .hasPrefix(
                        "swift sdk list\ncurl \(Self.download(of: missing))\nswift package compute-checksum \(Self.archive(of: missing))\nswift sdk install \(Self.archive(of: missing))\nswift build --swift-sdk \(Fleet.Shader.sdk) "
                    )
            )
            let held = try Self.stage(["Sources/Kit/A.swift": Self.wgsl], swift: "echo \(Fleet.Shader.sdk)\n\(Self.builder)")
            _ = try Self.package(held).generated()
            #expect(try held.read("calls").hasPrefix("swift sdk list\nswift build "))
        }

        @Test func `the objects of the target are linked, and the others only where they are asked for`() throws {
            let build = ".build/wasm32-unknown-wasip1/release"
            let folder = try Self.stage(["Sources/Kit/A.swift": Self.wgsl], swift: "\(Self.builder) \(build)/Other.build\ntouch \(build)/Kit.build/b.o \(build)/Kit.build/a.o \(build)/Other.build/c.o")
            _ = try Self.package(folder).generated()
            let whole = "\(folder.path)/kit/\(build)"
            #expect(
                try folder.read("calls").split(separator: "\n").last
                    == "wasm-ld --no-entry --gc-sections --allow-undefined --strip-debug \(whole)/Kit.build/a.o \(whole)/Kit.build/b.o --start-lib \(whole)/Other.build/c.o --end-lib -o \(whole)/shader.wasm"
            )
        }

        @Test func `what stops a shader from being made is named with its step`() throws {
            let source = ["Sources/Kit/A.swift": Self.wgsl]
            let bare = try Folder(["kit/Package.swift": ""])
            #expect(try Self.refusal(bare).contains("cannot list the files of \(bare.path)/kit: "))
            #expect(try Self.refusal(Self.stage(source, swift: "echo out; echo told >&2; exit 3")).contains("cannot list the Swift SDKs:\nout\ntold\n"))
            #expect(try Self.refusal(Self.stage(source, linker: "exit 0")).contains("cannot read .build/wasm32-unknown-wasip1/release/shader.wasm: "))
            #expect(try Self.refusal(Self.stage(source, linker: "for last; do :; done; echo text > \"$last\"")).contains("Kit did not link to a module: "))
            #expect(try Self.refusal(Self.stage(source, linker: "for last; do :; done; printf '\\000asm\\001\\000\\000\\000' > \"$last\"")).contains("Kit has no text in "))
            let absent = try Self.stage(source)
            try absent.remove("bin/swift")
            #expect(try Self.refusal(absent).contains("cannot list the Swift SDKs: \(absent.path)/bin/swift did not start: "))
            #expect(try Self.refusal(Self.stage(["Sources/Kit/A\u{1}.swift": Self.wgsl])).contains("Sources/Kit/A\u{1}.swift is not a path: "))
        }

        @Test func `a file whose folder is gone is not written`() throws {
            let folder = try Self.stage([:])
            let package = Self.package(folder)
            let path = try #require(Git.Path(rawValue: "Sources/Kit/A.swift"))
            var refused = ""
            do throws(Fleet.Error) {
                try package.write(.init(path: path, current: "", wanted: "text"))
            } catch {
                refused = "\(error)"
            }
            #expect(refused.contains("cannot write Sources/Kit/A.swift: "))
        }
    }
#endif
