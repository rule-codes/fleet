#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Environment
    import Fleet
    import IETF_RFC_3986
    import NIST_FIPS_180
    import Fleet_Shader
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Shader {
        @Suite(.hang) struct Test {
            static func stage() async throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                try stage.tool(
                    "swift",
                    "case \"$1 $2\" in \"package compute-checksum\") echo \(Fleet::Fleet.Shader.checksum.hex) ;; \"sdk install\") case \"$3\" in https:*) exit 134 ;; esac ;; *) mkdir -p .build/wasm32-unknown-wasip1/release ;; esac"
                )
                try stage.tool("curl", "exit 0")
                try stage.tool(
                    "wasm-ld",
                    "for last; do :; done; printf '\\000asm\\001\\000\\000\\000\\001\\006\\001\\140\\002\\177\\177\\000\\003\\002\\001\\000\\007\\017\\001\\013kernel_fill\\000\\000\\012\\004\\001\\002\\000\\013' > \"$last\""
                )
                try stage.write("let package = 1\n", to: "kit/Package.swift")
                try stage.write("// rule shader (WGSL): Kit, Kit.kernels\n", to: "kit/Sources/Kit/Kit.kernels.swift")
                try stage.write("public enum Kit {}\n", to: "kit/Sources/Kit/Kit.swift")
                _ = try await stage.repository("kit")
                return stage
            }

            @Test
            func `a stale file is named by a check and written without one, and is then fresh`() async throws {
                let stage = try await Self.stage()
                let home = ["HOME": stage.root]
                let file = "Sources/Kit/Kit.kernels.swift"
                let before = try stage.text("kit/\(file)")
                #expect(try await stage.run("shader", "--check", exit: 1, in: "kit", environment: home).out == "\(file): stale\n")
                #expect(try stage.text("kit/\(file)") == before)
                #expect(try await stage.run("shader", in: "kit", environment: home).out == "\(file): written\n")
                #expect(try stage.text("kit/\(file)").contains("static let kernels"))
                #expect(try await stage.run("shader", "--check", in: "kit", environment: home).out == "\(file): fresh\n")
            }

            @Test
            func `the release that is installed in the home folder is taken before the one on the path`() async throws {
                let stage = try await Self.stage()
                let folder = "\(stage.root)/Library/Developer/Toolchains/swift-\(Fleet::Fleet.Shader.release)-RELEASE.xctoolchain/usr"
                try Fleet.Application.Compose.make(folder)
                try stage.tool("swift", "exit 1")
                let tools = try await Fleet.Application.Sweep.Lint.run([
                    "sh", "-c",
                    "cd \"$1\" && mkdir bin && printf '#!/bin/sh\\necho \(Fleet::Fleet.Shader.checksum.hex)\\nmkdir -p .build/wasm32-unknown-wasip1/release\\n' > bin/swift && cp \"$2\" bin/wasm-ld && chmod +x bin/*",
                    "sh", folder,
                    "\(stage.root)/bin/wasm-ld.sh",
                ])
                try #require(tools.code == 0)
                #expect(try await stage.run("shader", in: "kit", environment: ["HOME": stage.root]).out.hasSuffix(": written\n"))
            }

            @Test
            func `the release's WebAssembly SDK is installed where the toolchain does not list it`() async throws {
                let stage = try await Self.stage()
                let home = ["HOME": stage.root]
                _ = try await stage.run("shader", in: "kit", environment: home)
                let calls = try stage.calls
                #expect(
                    calls.prefix(5).map { $0.split(separator: " ").prefix(3).joined(separator: " ") } == [
                        "swift sdk list", "curl -sSfL --retry", "swift package compute-checksum", calls[3].split(separator: " ").prefix(3).joined(separator: " "), "swift build --swift-sdk",
                    ]
                )
                #expect(calls[1].hasSuffix(" \(Fleet::Fleet.Shader.download)"))
                #expect(calls[3].hasPrefix("swift sdk install /") && calls[3].hasSuffix("/kit/.build/sdk.tar.gz"))
                try stage.write("", to: "calls")
                try stage.tool("swift", "echo \(Fleet::Fleet.Shader.sdk); mkdir -p .build/wasm32-unknown-wasip1/release")
                _ = try await stage.run("shader", "--check", in: "kit", environment: home)
                #expect(try stage.text("calls").hasPrefix("swift sdk list\nswift build "))
            }

            @Test
            func `a program of the toolchain that does not start is named with the step`() throws {
                let equipment = Fleet.Application.Shader.Equipment(
                    root: try Fleet.Application.Compose.path("/"),
                    toolchain: try Fleet.Application.Compose.path("/absent")
                )
                #expect { try equipment.install() } throws: { "\($0)".contains("cannot list the Swift SDKs: /absent/swift did not start: ") }
            }

            @Test
            func `an SDK that is not listed or has another checksum stops the command, and is not installed`() async throws {
                let stage = try await Self.stage()
                let home = ["HOME": stage.root]
                let sdk = Fleet::Fleet.Shader.sdk
                try stage.tool("swift", "case \"$1 $2\" in \"package compute-checksum\") echo other ;; esac")
                let other = try await stage.run("shader", exit: 2, in: "kit", environment: home).err
                #expect(other.hasPrefix("rule codes shader: cannot install \(sdk): \(Fleet::Fleet.Shader.download) does not have the checksum \(Fleet::Fleet.Shader.checksum.hex):\nother"))
                #expect(try !stage.text("calls").contains("sdk install"))
                try stage.tool("swift", "echo out; echo told >&2; exit 3")
                #expect(try await stage.run("shader", exit: 2, in: "kit", environment: home).err == "rule codes shader: cannot list the Swift SDKs:\nout\ntold\n\n")
                try stage.tool("swift", "echo \(sdk); case \"$1\" in build) echo told >&2; exit 3 ;; esac")
                #expect(try await stage.run("shader", exit: 2, in: "kit", environment: home).err == "rule codes shader: cannot compile Kit:\n\(sdk)\ntold\n\n")
            }

            @Test
            func `what a shader cannot be made without is named`() async throws {
                let stage = try await Self.stage()
                #expect(try await stage.run("shader", exit: 2, environment: ["HOME": "/none"]).err == "rule codes shader: run it in a package directory; \(stage.root) has no Package.swift\n")
                let none = try await stage.run("shader", exit: 2, in: "kit", environment: ["HOME": "/none", "PATH": "/none:\(stage.root)"])
                #expect(none.err.hasPrefix("rule codes shader: no toolchain of swift-\(Fleet::Fleet.Shader.release)-RELEASE: neither /none/Library/"))
                for (name, reason) in [("HOME", "HOME is not set\n"), ("PATH", "no toolchain of ")] {
                    let bare = await #expect(processExitsWith: .exitCode(2), observing: [\.standardErrorContent]) {
                        [root = stage.root as Swift.String, name = name as Swift.String] in
                        try await Fleet.Instance.$current.withValue(.tested) {
                            try Fleet.Application.Stage.enter(root, ["HOME": "/none"], in: "\(root)/kit")
                            try Environment.write.unset(name)
                            var shader = Fleet.Application.Shader()
                            try await shader.run()
                        }
                    }
                    #expect(Swift.String(decoding: try #require(bare).standardErrorContent, as: Swift.UTF8.self).hasPrefix("rule codes shader: \(reason)"))
                }
                try stage.write("public enum Kit {}\n", to: "kit/Sources/Kit/Kit.kernels.swift")
                #expect(try await stage.run("shader", exit: 2, in: "kit", environment: ["HOME": "/none"]).err == "rule codes shader: no file of Sources begins with \"// rule shader:\"\n")
            }
        }
    }
#endif
