#if Command
    import Fleet
    import Fleet_Shader
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Released {
        @Suite struct Test {
            @Test
            func `the embedded check's key names the released toolchain, and no other platform's does`() {
                typealias Released = Fleet.Application.Sweep.Released
                #expect(Released.settings(platform: "embedded", flags: ["-x"]) == ["embedded", "released:\(Fleet::Fleet.Shader.release)", "-x"])
                #expect(Released.settings(platform: "windows", flags: ["-x"]) == ["windows", "-x"])
            }

            @Test
            func `only the released compiler stands for the released toolchain`() {
                typealias Released = Fleet.Application.Sweep.Released
                #expect(Released.runs("Swift version \(Fleet::Fleet.Shader.release) (swift-\(Fleet::Fleet.Shader.release)-RELEASE)"))
                #expect(!Released.runs("Swift version 6.5-dev (LLVM abc, Swift def)"))
            }

            @Test
            func `a target is built in release with the released kit`() {
                let released = Fleet.Application.Sweep.Released(swift: "swift", sdks: "/w/sdks")
                let arguments = released.build("A")
                #expect(arguments.starts(with: ["build", "-c", "release", "--swift-sdk", Fleet::Fleet.Shader.sdk, "--swift-sdks-path", "/w/sdks"]))
                #expect(arguments.suffix(2) == ["--target", "A"])
            }
        }
    }
#endif
