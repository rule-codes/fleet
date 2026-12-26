#if Command
    import Rule
    import Testing

    @testable import Rule_Command

    @Suite struct `Rule.Application.Test Tests` {
        @Test func `a package with a test target is built once and then tested, one without is built, and the tests package is tested`() {
            let tested = Rule.Application.Test.steps(manifest: ".testTarget(name: \"A Tests\")", tests: true)
            #expect(tested.map(\.directory) == [".", ".", ".", "Tests", "Tests"])
            #expect(
                tested.map(\.arguments) == [
                    ["--version"],
                    Rule.Application.Test.Limits.build,
                    ["test", "-c", "release", "--enable-all-traits", "--skip-build"],
                    Rule.Application.Test.Limits.build,
                    ["test", "-c", "release", "--enable-all-traits", "--skip-build"],
                ]
            )
            let built = Rule.Application.Test.steps(manifest: ".target(name: \"A\")", tests: false)
            #expect(built.map(\.arguments) == [["--version"], ["build", "-c", "release", "--enable-all-traits"]])
        }

        @Test func `a fork's library is built with every trait and its tests run with the default traits`() {
            let steps = Rule.Application.Test.steps(manifest: ".testTarget(name: \"A Tests\")", tests: false, forked: true)
            #expect(
                steps.map(\.arguments) == [
                    ["--version"],
                    ["build", "-c", "release", "--enable-all-traits"],
                    ["build", "--build-tests", "-c", "release", "-Xswiftc", "-enable-testing"],
                    ["test", "-c", "release", "-Xswiftc", "-enable-testing", "--skip-build"],
                ]
            )
        }

        @Test func `on Windows each package is resolved first and built in a short folder by the native build system`() {
            let steps = Rule.Application.Test.steps(manifest: ".testTarget(name: \"A Tests\")", tests: true, windows: true)
            let native = ["--build-system", "native", "--scratch-path"]
            let test = ["test", "-c", "release", "--enable-all-traits", "--skip-build"]
            #expect(steps.map(\.directory) == [".", ".", ".", ".", "Tests", "Tests", "Tests"])
            #expect(
                steps.map(\.arguments) == [
                    ["--version"],
                    ["package", "resolve", "--enable-all-traits", "--scratch-path", "C:/b"],
                    Rule.Application.Test.Limits.build + native + ["C:/b"],
                    test + native + ["C:/b"],
                    ["package", "resolve", "--enable-all-traits", "--scratch-path", "C:/t"],
                    Rule.Application.Test.Limits.build + native + ["C:/t"],
                    test + native + ["C:/t"],
                ]
            )
        }

        @Test func `a crash of the package manager is told from an error of the package`() {
            for code in [127, 132, 139, -1_073_741_819] as [Int32] { #expect(Rule.Application.Test.crashed(code)) }
            for code in [0, 1, 2] as [Int32] { #expect(!Rule.Application.Test.crashed(code)) }
        }

        @Test func `the index is read from the checkout's build folders, or from the build directory named`() {
            #expect(
                Rule.Application.Test.Required.stores(root: "/a", build: "") == [
                    "/a/.build/out/v5", "/a/.build/debug/index/store/v5", "/a/.build/release/index/store/v5", "/a/Tests/.build/out/v5",
                ]
            )
            #expect(
                Rule.Application.Test.Required.stores(root: "/a", build: "/w/build") == [
                    "/w/build/out/v5", "/w/build/debug/index/store/v5", "/w/build/release/index/store/v5", "/w/build/tests/out/v5",
                ]
            )
        }
    }
#endif
