#if Command
    import Fleet
    import Git
    import JSON
    import Testing

    @testable import Fleet_Sweep

    @Suite struct `Fleet.Sweep.Uncompiled Tests` {
        typealias Uncompiled = Fleet.Sweep.Uncompiled

        static let getgid = #"Tests\ZipTests\ZipTests.swift:132:27: error: cannot find 'getgid' in scope"#

        static let tests = ["Tests/ZipTests"].compactMap(Git.Path.init(rawValue:))

        static func fork(_ lines: Swift.String...) -> Uncompiled {
            .init(log: lines.map { #"C:\f\work\fleet\zip\"# + $0 }.joined(separator: "\r\n"), of: "fleet/zip", tests: Self.tests)
        }

        static func original(_ lines: Swift.String...) -> Uncompiled {
            .init(log: lines.map { #"C:\f\work\originals\zip\"# + $0 }.joined(separator: "\r\n"), of: "originals/zip", tests: Self.tests)
        }

        @Test func `an error on Windows is placed in its file, once, and a line of the code frame is none`() {
            let found = Uncompiled(
                log: "C:\\f\\work\\fleet\\zip\\\(Self.getgid)\r\n132 |  getgid()\r\n    |  `- error: cannot find 'getgid' in scope\r\nC:\\f\\work\\fleet\\zip\\\(Self.getgid)\r\nerror: fatalError\r\n",
                of: "fleet/zip",
                tests: Self.tests
            )
            #expect(found.isInTestsAlone)
            #expect(found.files.map(\.description) == ["Tests/ZipTests/ZipTests.swift"])
            #expect(found.tests.map(\.description) == ["Tests/ZipTests/ZipTests.swift:132:27: error: cannot find 'getgid' in scope"])
        }

        @Test func `an original that does not build there, or gives the same errors, is the ground`() {
            let fork = Self.fork(Self.getgid)
            let unbuilt = fork.ground(in: Self.original(#"Sources\CZLib\shim.h:19:10: fatal error: 'zlib.h' file not found"#))
            #expect(unbuilt?.contains("'getgid'") == true && unbuilt?.contains("the original does not build here: ") == true && unbuilt?.contains("'zlib.h' file not found") == true)
            #expect(fork.ground(in: Self.original(Self.getgid))?.hasSuffix("the original's own tests fail here with the same errors") == true)
        }

        @Test func `an original that compiles, or fails elsewhere in its tests, is no ground`() {
            let fork = Self.fork(Self.getgid)
            #expect(fork.ground(in: Self.original()) == nil)
            #expect(fork.ground(in: Self.original(#"Tests\ZipTests\ZipTests.swift:9:1: error: cannot find 'getpwnam' in scope"#)) == nil)
        }

        @Test(arguments: [
            #"Sources\Zip\Zip.swift:1:2: error: no"#, #"Tests\OtherTests\A.swift:1:2: error: no"#, #"Tests\ZipTests\ZipTests.swift:10: error: -[ZipTests.A testB] : XCTAssertTrue failed"#,
        ])
        func `an error of the library, outside the tests, or of a test that ran leaves no ground`(line: Swift.String) {
            let original = Self.original(#"Sources\CZLib\shim.h:19:10: error: 'zlib.h' file not found"#)
            #expect(Self.fork(Self.getgid, line).ground(in: original) == nil)
            #expect(Self.fork(line).ground(in: original) == nil)
        }

        @Test func `a linker's error and one inside a macro's expansion lie outside the tests`() {
            for line in ["lld-link: error: undefined symbol: a", "macro expansion #expect:1:1: error: no"] {
                #expect(!Uncompiled(log: line, of: "fleet/zip", tests: Self.tests).isInTestsAlone)
            }
        }

        @Test func `a test target's folder is its path, or the one SwiftPM looks in`() throws {
            let dump = try JSON.parse(#"{"targets": [{"name": "A", "type": "test"}, {"name": "B", "type": "test", "path": "Own"}, {"name": "C", "type": "regular"}]}"#)
            #expect(Uncompiled.folders(of: dump).mapValues(\.description) == ["A": "Tests/A", "B": "Own"])
        }
    }
#endif
