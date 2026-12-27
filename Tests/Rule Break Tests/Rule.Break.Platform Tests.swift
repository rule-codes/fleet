#if Command
    import Rule
    import Rule_Break
    import Testing

    @Suite struct `Rule.Break.Platform Tests` {
        static func compiles(_ condition: Swift.String, on platform: Rule.Break.Platform = .init(system: "Linux", architecture: "x86_64")) -> Swift.Bool {
            platform.compiles("#if \(condition)\n    let a = 1\n#endif\n")
        }

        @Test func `a flag that is given decides a condition, and one that is not leaves it open`() {
            let given = Rule.Break.Platform(system: "Linux", flags: ["Glob": false, "Fast": true])
            #expect(!Self.compiles("Glob", on: given))
            #expect(!Self.compiles("Glob && Other", on: given))
            #expect(!Self.compiles("!Fast", on: given))
            #expect(Self.compiles("Fast", on: given))
            #expect(Self.compiles("Glob || Other", on: given))
            #expect(Self.compiles("!Other", on: given))
        }

        @Test func `a machine of another width or byte order leaves the condition open`() {
            let other = Rule.Break.Platform(system: "WASI", architecture: "wasm32")
            for condition in ["_endian(big)", "_endian(little)", "_pointerBitWidth(_32)", "_pointerBitWidth(_64)", "arch(wasm32)", "os(WASI)"] {
                #expect(Self.compiles(condition, on: other), "\(condition)")
            }
            #expect(!Self.compiles("arch(x86_64)", on: other))
            #expect(Self.compiles("_endian(little) && _pointerBitWidth(_64)"))
        }

        @Test func `a condition of another form, with no value or of an unknown name is open`() {
            for condition in ["compiler(>=6)", "hasFeature(Lifetimes)", "canImport(Kit)", "targetEnvironment(other)", "os()", "A == B", "true", "(true)", "canImport(Glibc)"] {
                #expect(Self.compiles(condition), "\(condition)")
            }
            #expect(!Self.compiles("false"))
            #expect(!Self.compiles("targetEnvironment(macCatalyst)"))
        }

        @Test func `a file without a statement compiles to nothing, and one with an empty branch too`() {
            let linux = Rule.Break.Platform()
            #expect(!linux.compiles("// a note"))
            #expect(!linux.compiles("#if os(Linux)\n#endif"))
            #expect(!linux.compiles("#if os(Linux)\n#if os(Windows)\nlet a = 1\n#endif\n#endif"))
        }

        @Test func `an operator this reader does not know changes no count`() {
            let text = "#if os(Linux)\nlet a = b <=> c\n@Test func d() {}\n#endif"
            #expect(Rule.Break.Platform().compiles(text))
            #expect(Rule.Break.Platform().tests(in: text).compiled == 1)
        }

        @Test func `the tests of a file are counted, and those this platform compiles apart`() {
            let text = """
                import Testing
                @Test func a() {}
                @Suite struct Side {
                    @Testing.Test func b() {}
                    @Testing::Test(arguments: [1]) func c(_ d: Int) {}
                    @inlinable func e() {}
                    func f() {}
                    #if os(Windows)
                        @Test func g() {}
                    #elseif Other
                        @Test func h() {}
                    #else
                        @Test func i() {}
                    #endif
                }
                final class Old: XCTestCase { func testA() {} }
                final class Older: XCTest.XCTestCase {}
                class Plain: Base {}
                class Bare {}
                class Third {}
                """
            let tests = Rule.Break.Platform(system: "Linux").tests(in: text)
            #expect(tests.declared == 8)
            #expect(tests.compiled == 7)
            #expect(Rule.Break.Platform(system: "Windows").tests(in: text).compiled == 6)
        }
    }
#endif
