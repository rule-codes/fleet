#if Command
    import JSON
    import Fleet
    import Testing

    @testable import Fleet_Sweep

    @Suite(.tested) struct `Fleet.Sweep.Fixture Tests` {
        func results(_ text: Swift.String) throws -> [JSON] {
            try JSON.parse(text).array ?? []
        }

        @Test func `each check has the package that fails as its check can`() {
            #expect(Fleet.Sweep.Fixture(check: "linux-release") == .tests)
            #expect(Fleet.Sweep.Fixture(check: "windows") == .tests)
            #expect(Fleet.Sweep.Fixture(check: "embedded") == .build)
            #expect(Fleet.Sweep.Fixture(check: "allocations") == .allocations)
            #expect(Fleet.Sweep.Fixture(check: "validate") == .allocations)
            #expect(Fleet.Sweep.Fixture(check: "coverage") == .reports)
            #expect(Fleet.Sweep.Fixture(check: "hidden") == .hidden)
            #expect(Fleet.Sweep.Fixture(check: "hops") == .hidden)
            for check in ["traps", "waivers"] { #expect(Fleet.Sweep.Fixture(check: check) == .places) }
            #expect(Fleet.Sweep.Fixture(check: "fetch") == .fetch)
            #expect(Fleet.Sweep.Fixture(check: "break") == .breaks)
        }

        @Test func `a red for the stated reason is a failure, a green or another red is not`() throws {
            let fixture = Fleet.Sweep.Fixture.tests
            #expect(fixture.judge(check: "linux", results: try results(#"[{"name":"must-fail","state":"red","detail":"a test fails: the package that must fail"}]"#), logs: "").failed)
            #expect(fixture.judge(check: "linux", results: try results(#"[{"name":"must-fail","state":"red","detail":"a test fails"}]"#), logs: "✘ the package that must fail").failed)
            #expect(!fixture.judge(check: "linux", results: try results(#"[{"name":"must-fail","state":"red","detail":"no such module"}]"#), logs: "").failed)
            #expect(!fixture.judge(check: "linux", results: try results(#"[{"name":"must-fail","state":"green","detail":"its tests pass"}]"#), logs: "the package that must fail").failed)
            #expect(!fixture.judge(check: "linux", results: [], logs: "the package that must fail").failed)
        }

        @Test func `the stated reason is read as Xcode prints it, with a capital first letter`() throws {
            let red = try results(#"[{"name":"must-fail","state":"red","detail":"Must Fail.swift:1:8: error: The package that must fail (in target 'Must Fail' from project 'must-fail')"}]"#)
            for check in ["ios", "tvos", "watchos", "visionos"] {
                #expect(Fleet.Sweep.Fixture(check: check).judge(check: check, results: red, logs: "").failed, "\(check)")
            }
        }

        @Test func `an allocation count fails as stated only with a call over its limit`() throws {
            let fixture = Fleet.Sweep.Fixture.allocations
            #expect(fixture.judge(check: "allocations", results: try results(#"[{"name":"must-fail","state":"red","over":1,"detail":""}]"#), logs: "").failed)
            #expect(!fixture.judge(check: "allocations", results: try results(#"[{"name":"must-fail","state":"red","detail":"did not build"}]"#), logs: "").failed)
            #expect(!fixture.judge(check: "allocations", results: try results(#"[{"name":"must-fail","state":"green","over":0,"detail":""}]"#), logs: "").failed)
        }

        @Test func `a sweep with no green and no red measured only when nothing planned was left`() throws {
            #expect(Fleet.Sweep.Fixture.measured(results: try results(#"[{"state":"notrun"},{"state":"red"}]"#), planned: true))
            #expect(!Fleet.Sweep.Fixture.measured(results: try results(#"[{"state":"notrun"},{"state":"excepted"}]"#), planned: true))
            #expect(!Fleet.Sweep.Fixture.measured(results: [], planned: true))
            #expect(Fleet.Sweep.Fixture.measured(results: try results(#"[{"state":"offplatform"}]"#), planned: true))
            #expect(Fleet.Sweep.Fixture.measured(results: [], planned: false))
        }

        @Test func `a package no runner can read is no failure of the check`() throws {
            let unread = #"{"state":"notrun","detail":"its resolve needs a repository this runner cannot read"}"#
            let needs = #"{"state":"notrun","detail":"it depends on a package that needs a repository this runner cannot read"}"#
            #expect(Fleet.Sweep.Fixture.measured(results: try results("[\(unread),\(needs)]"), planned: true))
            #expect(!Fleet.Sweep.Fixture.measured(results: try results(#"[\#(unread),{"state":"notrun","detail":"the build did not end"}]"#), planned: true))
        }

        @Test func `each check's package is refused without its stated reason`() throws {
            let cases: [(check: Swift.String, stated: Swift.String, logs: Swift.String, other: Swift.String)] = [
                ("fetch", #"[{"name":"must-fail","state":"red","detail":"no versions of must-fail match 999.0.0"}]"#, "", #"[{"name":"must-fail","state":"red","detail":"no line"}]"#),
                ("validate", #"[{"name":"must-fail","state":"red","detail":"README-161"}]"#, "", #"[{"name":"must-fail","state":"red","detail":"README-presence"}]"#),
                ("readme", #"[{"name":"must-fail","state":"red","detail":"does not write `## By hand`"}]"#, "", #"[{"name":"must-fail","state":"red","detail":"README-GENERATED 1"}]"#),
                ("coverage", #"[{"name":"must-fail","state":"red"}]"#, #"{"function":"static MustFail.never()","state":"never executed"}"#, #"[{"name":"must-fail","state":"green"}]"#),
                ("conformances", #"[{"name":"must-fail","state":"red"}]"#, #"{"type":"MustFail","finding":"possible and missing"}"#, #"[{"name":"must-fail","state":"notrun"}]"#),
                (
                    "laws", #"[{"name":"must-fail","state":"red"}]"#,
                    #"{"law":"MustFail.Laws.idle(_:)","state":"never executed"}"# + "\n" + #"{"law":"MustFail.Laws.kept(_:)","state":"executed"}"#,
                    #"[{"name":"must-fail","state":"green"}]"#
                ),
                (
                    "standard", #"[{"name":"ietf-rfc-8174","state":"red","detail":"RFC 8174: 4 parts, 1 shown, 2 left out, 0 not done yet: section 1 (Introduction): neither shown nor left out"}]"#,
                    "",
                    #"[{"name":"ietf-rfc-8174","state":"red","detail":"RFC 8174: 4 parts, 0 shown, 2 left out, 0 not done yet: section 1 (Introduction): neither shown nor left out"}]"#
                ),
                ("interface", #"[{"name":"must-not-build","state":"notrun","detail":"the package that must fail"}]"#, "", #"[{"name":"must-not-build","state":"green"}]"#),
                ("lint", #"[{"name":"must-fail","rules":[{"rule":"foundation import","findings":1}]}]"#, "", #"[{"name":"must-fail","rules":[]}]"#),
                (
                    "traps", #"[{"name":"must-fail","state":"red","detail":"1 of 1 places left: Sources/Must Fail/Must Fail.swift:4"}]"#, "",
                    #"[{"name":"must-fail","state":"green","detail":"0 of 0 places left"}]"#
                ),
                (
                    "waivers", #"[{"name":"must-fail","state":"red","detail":"1 of 1 places left: Sources/Must Fail/Must Fail.swift:1"}]"#, "",
                    #"[{"name":"must-fail","state":"notrun","detail":"Sources/Must Fail/Must Fail.swift"}]"#
                ),
                ("hops", #"[{"name":"must-fail","state":"green","switches":1}]"#, "", #"[{"name":"must-fail","state":"green","switches":0}]"#),
                (
                    "break", #"[{"name":"must-fail","state":"red","detail":"1 of 2 changes noticed by no test: Sources/Must Fail/Must Fail.swift:3"}]"#, "",
                    #"[{"name":"must-fail","state":"red","detail":"1 stretches of code run by no test: Sources/Must Fail/Must Fail.swift:3"}]"#
                ),
                ("hidden", #"[{"name":"must-fail","state":"green","hidden":1}]"#, "", #"[{"name":"must-fail","state":"notrun"}]"#),
            ]
            for (check, stated, logs, other) in cases {
                let fixture = Fleet.Sweep.Fixture(check: check)
                #expect(fixture.judge(check: check, results: try results(stated), logs: logs).failed, "\(check)")
                #expect(!fixture.judge(check: check, results: try results(other), logs: "").failed, "\(check)")
            }
        }

        @Test func `a laws check that sees no law run is refused, though its package is red`() throws {
            let logs = #"{"law":"MustFail.Laws.idle(_:)","state":"never executed"}"# + "\n" + #"{"law":"MustFail.Laws.kept(_:)","state":"never executed"}"#
            #expect(!Fleet.Sweep.Fixture.reports.judge(check: "laws", results: try results(#"[{"name":"must-fail","state":"red"}]"#), logs: logs).failed)
        }

        @Test func `the package that does not fail differs only in its source`() {
            for fixture in [Fleet.Sweep.Fixture.tests, .build, .allocations] {
                let broken = fixture.files(broken: true)
                let passing = fixture.files(broken: false)
                #expect(broken.map(\.path) == passing.map(\.path))
                #expect(broken.first?.text == passing.first?.text)
                #expect(broken[1].text != passing[1].text)
            }
        }

        static let all: [Fleet.Sweep.Fixture] = [.tests, .build, .allocations, .reports, .lint, .hidden, .places]

        static func text(_ path: Swift.String, of fixture: Fleet.Sweep.Fixture, broken: Swift.Bool) throws -> Swift.String {
            try #require(fixture.files(broken: broken).first { $0.path == path }?.text)
        }

        @Test func `each package has its files, and only the reports have a second package that cannot build`() {
            let own = ["Package.swift", "Sources/Must Fail/Must Fail.swift"]
            let test = "Tests/Must Fail Tests/Must Fail Tests.swift"
            #expect(
                Self.all.map { $0.files(broken: true).map(\.path) } == [
                    own + [test], own, own + ["README.md"], own + [test, "Tests/Support/MustFail.Laws.swift", "README.md"], own, own, own,
                ]
            )
            #expect(Self.all.map(\.packages) == [["must-fail"], ["must-fail"], ["must-fail"], ["must-fail", "must-not-build", "ietf-rfc-8174"], ["must-fail"], ["must-fail"], ["must-fail"]])
            #expect(Self.all.map { $0.earlier.map(\.text) } == [[], [], [], [], ["# must-fail\n"], [], []])
            #expect(Self.all.flatMap(\.earlier).allSatisfy { $0.path == "README.md" })
        }

        @Test func `only the package with laws has the target that holds them, and only a tested package has tests`() throws {
            let support = #".target(name: "Must Fail Test Support", dependencies: ["Must Fail"], path: "Tests/Support")"#
            let manifests = try Self.all.map { try Self.text("Package.swift", of: $0, broken: true) }
            #expect(manifests.map { $0.contains(support) } == [false, false, false, true, false, false, false])
            #expect(manifests.map { $0.contains(".testTarget(") } == [true, false, false, true, false, false, false])
            #expect(manifests[0].contains(#"dependencies: ["Must Fail"]),"#))
            #expect(manifests[3].contains(#"dependencies: ["Must Fail", "Must Fail Test Support"]),"#))
            #expect(manifests.allSatisfy { $0.contains("name: \"must-fail\"") })
        }

        @Test func `the package that no interface is read of has a manifest that stops, and builds when it is whole`() {
            let broken = Fleet.Sweep.Fixture.reports.unbuildable(broken: true)
            let whole = Fleet.Sweep.Fixture.reports.unbuildable(broken: false)
            #expect(broken.map(\.path) == ["Package.swift", "Sources/Must Fail/Must Fail.swift"])
            #expect(broken.map(\.text) == ["// swift-tools-version: 6.4\n\n#error(\"the package that must fail\")\n", "public enum MustFail {}\n"])
            #expect(whole.map(\.path) == broken.map(\.path))
            #expect(whole.first?.text.contains("name: \"must-not-build\"") == true)
            #expect(whole.first?.text.contains(".testTarget(") == false)
        }

        @Test(arguments: [true, false])
        func `the README of the package for fetch names the macOS its manifest asks for`(broken: Swift.Bool) throws {
            #expect(try Self.text("Package.swift", of: .fetch, broken: broken).contains("platforms: [.macOS(.v27)],"))
            #expect(try Self.text("README.md", of: .fetch, broken: broken).hasSuffix("\n## Platforms\n\n- macOS 27\n"))
        }

        @Test func `each package breaks what its check looks for, and the whole one does not`() throws {
            let breaks: [(fixture: Fleet.Sweep.Fixture, path: Swift.String, broken: Swift.String, whole: Swift.String)] = [
                (.tests, "Sources/Must Fail/Must Fail.swift", "broken = true", "broken = false"),
                (.build, "Sources/Must Fail/Must Fail.swift", "#error(\"the package that must fail\")", "public enum MustFail {}"),
                (.breaks, "Tests/Must Fail Tests/Must Fail Tests.swift", "_ = MustFail.columns()", "#expect(MustFail.columns() == 3)"),
                (.allocations, "Sources/Must Fail/Must Fail.swift", "values.append(index)", "over() -> Swift.Int { 1_000 }"),
                (.allocations, "README.md", "# Must Fail\n", "# must-fail\n"),
                (.reports, "Sources/Must Fail/Must Fail.swift", "public struct MustFail {", "public struct MustFail: Swift.Sendable, Swift.Hashable {"),
                (.reports, "Tests/Must Fail Tests/Must Fail Tests.swift", "kept(MustFail(value: 1)))\n}", "#expect(MustFail.never() == 1)\n    #expect(MustFail.Laws.idle(MustFail(value: 1)))"),
                (.lint, "Sources/Must Fail/Must Fail.swift", "import Foundation\n", "public enum MustFail {}\n"),
                (.places, "Sources/Must Fail/Must Fail.swift", "values.first!", "Swift.Int? { values.first }"),
                (.places, "Sources/Must Fail/Must Fail.swift", "@unchecked Swift.Sendable", "public enum MustFail {"),
                (.hidden, "Sources/Must Fail/Must Fail.swift", "nonisolated(unsafe) var total = 0", "read(_ total: Swift.Int) -> Swift.Int { total + 1 }"),
            ]
            for (fixture, path, broken, whole) in breaks {
                #expect(try Self.text(path, of: fixture, broken: true).contains(broken), "\(fixture) \(path)")
                #expect(try !Self.text(path, of: fixture, broken: false).contains(broken), "\(fixture) \(path)")
                #expect(try Self.text(path, of: fixture, broken: false).contains(whole), "\(fixture) \(path)")
            }
            #expect(try Self.text("README.md", of: .reports, broken: true) == "# must-fail\n\n## By hand\n\nA line.\n")
            #expect(try Self.text("README.md", of: .reports, broken: false) == "# must-fail\n")
            #expect(try Self.text("Tests/Support/MustFail.Laws.swift", of: .reports, broken: true).contains("public static func kept("))
            #expect(try Self.text("Tests/Must Fail Tests/Must Fail Tests.swift", of: .tests, broken: true).contains("#expect(!MustFail.broken, \"the package that must fail\")"))
            #expect(try Self.text("Tests/Must Fail Tests/Must Fail Tests.swift", of: .reports, broken: true).contains("import Must_Fail_Test_Support"))
        }

        @Test func `the package named after an RFC tags one clause, and only the broken inventory leaves another open`() throws {
            let paths = ["Package.swift", "Sources/Must Show/Must Show.swift", "Tests/Must Show Tests/Must Show Tests.swift"]
            #expect(Fleet.Sweep.Fixture.tagged.map(\.path) == paths)
            #expect(Fleet.Sweep.Fixture.tagged[0].text.contains("name: \"ietf-rfc-8174\""))
            #expect(Fleet.Sweep.Fixture.tagged[2].text.contains("@Tag static var `section 2`: Self"))
            #expect(Fleet.Sweep.Fixture.excludes(broken: true).flatMap(\.what) == ["section 3", "section 4"])
            #expect(Fleet.Sweep.Fixture.excludes(broken: false).flatMap(\.what) == ["section 1", "section 3", "section 4"])
        }

        @Test func `the results of a check that runs on one machine are in its own file`() {
            for check in ["allocations", "validate", "interface", "readme", "coverage", "conformances", "laws", "standard", "lint", "hops", "hidden", "traps", "waivers"] {
                #expect(Fleet.Sweep.Fixture.results(of: check) == "\(check)-1.jsonl")
            }
            #expect(Fleet.Sweep.Fixture.results(of: "linux") == "results.jsonl")
        }

        @Test func `a package that fails without what its check looks for is refused with why`() throws {
            let red = #"[{"name":"must-fail","state":"red","detail":"d"}]"#
            let cases: [(check: Swift.String, results: Swift.String, logs: Swift.String, why: Swift.String)] = [
                ("linux", "[]", "", "it has no result"),
                ("linux", red, "", "it is red for another reason: red d"),
                ("linux", #"[{"name":"must-fail","state":"green"}]"#, "", "it is not red: green "),
                ("lint", #"[{"name":"must-fail"}]"#, "", "it has no finding of "),
                ("lint", #"[{"name":"must-fail","rules":[{"rule":"foundation import"}]}]"#, "", "it has no finding of "),
                ("hops", #"[{"name":"must-fail"}]"#, "", "no function can change executor:  "),
                ("hidden", #"[{"name":"must-fail"}]"#, "", "no function reads state it is not given:  "),
                ("interface", #"[{"name":"must-not-build","state":"notrun","detail":"d"}]"#, "", "it is refused for another reason: notrun d"),
                ("interface", #"[{"name":"must-not-build"}]"#, "", "its interface was read:  "),
                ("allocations", red, "", "it is red with no call over its limit: red d"),
                ("validate", red, "", "it is red without README-161: red d"),
                ("traps", red, "", "it is red without a place in Sources/Must Fail/Must Fail.swift: red d"),
                ("waivers", red, "", "it is red without a place in Sources/Must Fail/Must Fail.swift: red d"),
                ("readme", red, "", "it is red without ## By hand: red d"),
                ("coverage", red, "MustFail.never()\nnever executed", "MustFail.never() is not named as never executed: red d"),
                ("conformances", red, "\"MustFail\"\npossible and missing", "no conformance of MustFail is named as possible and missing: red d"),
                ("laws", red, #""law" MustFail.Laws.idle(_:) "executed""#, "MustFail.Laws.idle(_:) is not named as a law no test runs: red d"),
                ("laws", red, #""law" MustFail.Laws.idle(_:) "never executed""#, "MustFail.Laws.kept(_:), which a test runs, is not named as executed: red d"),
                ("standard", #"[{"name":"ietf-rfc-8174","state":"red","detail":"d"}]"#, "", "it is red without the part that nothing shows: red d"),
                (
                    "standard", #"[{"name":"ietf-rfc-8174","state":"red","detail":"section 1 (Introduction): neither shown nor left out"}]"#, "",
                    "the part that a test shows is not shown: red "
                ),
            ]
            for (check, results, logs, why) in cases {
                let judged = Fleet.Sweep.Fixture(check: check).judge(check: check, results: try self.results(results), logs: logs)
                #expect(!judged.failed, "\(check)")
                #expect(judged.detail.hasPrefix(why), "\(check): \(judged.detail)")
            }
            let logged = Fleet.Sweep.Fixture.reports.judge(check: "interface", results: try results(#"[{"name":"must-not-build","state":"notrun"}]"#), logs: "the package that must fail")
            #expect(logged.failed)
            #expect(logged.detail == "it fails for its stated reason: ")
        }
    }
#endif
