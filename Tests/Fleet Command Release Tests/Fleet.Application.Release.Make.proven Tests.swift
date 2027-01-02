#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Fleet
    import Fleet_Sweep
    import Git
    import Standard_Library_Extensions_Test_Support
    import Sweep
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension `Fleet.Application.Release Tests` {
        @Suite(.instance, .hang) struct Proven {
            typealias Outer = `Fleet.Application.Release Tests`

            @Test
            func `a set that does not build by version gets no tag`() async throws {
                try await Outer.release { root, copies in
                    try await Outer.Commands.change("middle", in: root, ["Sources/middle_module/middle_module.swift": "public let middle: Absent = 1\n"])
                    try await Outer.plan(in: root)
                    let make = Release.Make(into: root, remote: copies)
                    await #expect { try await make.made() } throws: { "\($0)".contains("the set does not build by version, so no tag was made: ") }
                    for name in ["low", "middle", "top"] { #expect(try await Outer.tag(name, in: copies).isEmpty) }
                }
            }
        }

        @Suite(.instance, .hang) struct Versions {
            typealias Outer = `Fleet.Application.Release Tests`

            static func released(_ body: (_ root: Swift.String) async throws -> Void) async throws {
                try await Outer.release { root, _ in
                    try await Outer.Commands.change("low", in: root, ["Sources/low_module/low_module.swift": "public struct Low { public init() {} }\n"])
                    try await Outer.Commands.change("middle", in: root, ["Sources/middle_module/middle_module.swift": "public import low_module\npublic let part = Low()\n"])
                    let derived = try await Release.Derived(try Release.list(at: "\(root)/list.json"), in: "\(root)/first", site: "\(root)/site")
                    for step in derived.steps {
                        let site = "\(root)/site/rule-codes/\(step.name)"
                        _ = try await Release.Derived.git(["-C", site, "config", "receive.shallowUpdate", "true"])
                        _ = try await Release.Derived.git(["-C", "\(root)/first/fleet/\(step.name)", "push", "--quiet", site, "\(step.release):refs/tags/0.1.0"])
                    }
                    try await Outer.Commands.change("low", in: root, ["Sources/low_module/low_module.swift": "public struct Low { public init(_ value: Int) {} }\n"])
                    try await body(root)
                }
            }

            static func planned(
                _ versions: [Swift.String: Swift.String],
                released: Swift.Set<Swift.String> = [],
                unversioned: Swift.Set<Swift.String> = [],
                uncompared: Swift.Set<Swift.String> = [],
                takers: [(Swift.String, [Swift.String])] = [("low", ["rule-codes/middle"]), ("middle", ["rule-codes/top"])],
                catalogue: Swift.String = "packages.json",
                in root: Swift.String
            ) async throws -> [Swift.String] {
                let entries = try Outer.Commands.entries(in: root).map { entry in
                    let role = released.contains(entry.name) ? "released" : "row"
                    let version = unversioned.contains(entry.name) ? "" : ", \"version\": \"\(versions[entry.name] ?? "0.1.0")\""
                    return "{\"name\": \"\(entry.name)\", \"sha\": \"\(entry.commit)\", \"role\": \"\(role)\"\(version)}"
                }
                try Fleet.Application.Compose.write("[\(entries.joined(separator: ","))]", at: "\(root)/next.json")
                let list = try Release.list(at: "\(root)/next.json")
                let rows = list.repositories.map { entry in
                    let changes = entry.name == "low" ? "[{\"kind\": \"func\", \"name\": \"init\", \"isBreaking\": true}]" : "[]"
                    let compared = uncompared.contains(entry.name) ? "" : ", \"changes\": \(changes)"
                    return "{\"repository\": \"rule-codes/\(entry.name)\", \"head\": \"\(entry.commit)\", \"ready\": true, \"missing\": []\(compared)}"
                }
                try Fleet.Application.Compose.write("{\"ready\": [\(rows.joined(separator: ","))]}", at: "\(root)/ready.json")
                for entry in list.repositories {
                    let symbol =
                        switch entry.name {
                        case "low": "{\"module\": \"low_module\", \"kind\": \"struct\", \"name\": \"Low\", \"declaration\": \"struct Low\"}"
                        case "middle": "{\"module\": \"middle_module\", \"kind\": \"property\", \"name\": \"part\", \"declaration\": \"let part: Low\"}"
                        default: ""
                        }
                    try Fleet.Application.Compose.make("\(root)/interfaces/rule-codes/\(entry.name)")
                    try Fleet.Application.Compose.write("{\"head\": \"\(entry.commit)\", \"symbols\": [\(symbol)]}", at: "\(root)/interfaces/rule-codes/\(entry.name)/interface.json")
                }
                let entered = takers.map { "{\"repository\": \"rule-codes/\($0.0)\", \"taken\": [\($0.1.map { "\"\($0)\"" }.joined(separator: ","))]}" }
                try Fleet.Application.Compose.write("{\"entries\": [\(entered.joined(separator: ","))]}", at: "\(root)/packages.json")
                let plan = Release.Plan(
                    list: "\(root)/next.json",
                    measured: "\(root)/next.json",
                    ready: "\(root)/ready.json",
                    into: "\(root)/planned",
                    site: "\(root)/site",
                    catalogue: "\(root)/\(catalogue)",
                    interfaces: "\(root)/interfaces"
                )
                return try await plan.versions(list, in: try Fleet.Application.Tag.root("\(root)/planned"))
            }

            @Test
            func `a number lower than the computed one is refused, also where a break is only passed on`() async throws {
                try await Self.released { root in
                    let low = try await Self.planned(["low": "0.1.1", "middle": "0.2.0", "top": "0.1.1"], in: root)
                    #expect(low == ["rule-codes/low: the list gives it 0.1.1, and it needs 0.2.0 or higher: its func init changed since 0.1.0"])
                    let middle = try await Self.planned(["low": "0.2.0", "middle": "0.1.1", "top": "0.1.1"], in: root)
                    #expect(middle == ["rule-codes/middle: the list gives it 0.1.1, and it needs 0.2.0 or higher: rule-codes/low breaks, and its part shows Low"])
                    #expect(try await Self.planned(["low": "0.2.0", "middle": "0.2.0", "top": "0.1.1"], in: root) == [])
                }
            }

            @Test
            func `a row that the list gives no version is compared with none, and the rows above it still are`() async throws {
                try await Self.released { root in
                    let reasons = try await Self.planned(["middle": "0.1.1", "top": "0.1.1"], unversioned: ["low"], in: root)
                    #expect(reasons == ["rule-codes/middle: the list gives it 0.1.1, and it needs 0.2.0 or higher: rule-codes/low breaks, and its part shows Low"])
                }
            }

            @Test
            func `a version that cannot be decided is refused by that reason`() async throws {
                try await Self.released { root in
                    let reasons = try await Self.planned(["low": "0.1.1", "middle": "0.1.1", "top": "0.1.1"], uncompared: ["low"], in: root)
                    #expect(reasons.first == "rule-codes/low: its next version cannot be decided: census has not compared its head with 0.1.0")
                }
            }

            @Test
            func `without a breaking version census's catalogue is not asked for`() async throws {
                try await Self.released { root in
                    let reasons = try await Self.planned(["low": "0.1.1", "middle": "0.1.1", "top": "0.1.1"], catalogue: "absent.json", in: root)
                    #expect(reasons.map { $0.prefix(while: { $0 != ":" }) } == ["rule-codes/low", "rule-codes/middle"])
                }
            }

            @Test
            func `a breaking release says who takes it from outside, and names each row's takers in the order of the rows`() async throws {
                try await Self.released { root in
                    let reasons = try await Self.planned(
                        ["low": "0.2.0", "middle": "0.2.0"],
                        released: ["top"],
                        takers: [("middle", ["rule-codes/top"]), ("low", ["rule-codes/other", "apple/x"])],
                        in: root
                    )
                    let refused = [
                        "low: 0.2.0 breaks 0.1.0, and these take it and are not in the release: other",
                        "middle: 0.2.0 breaks 0.1.0, and these take it and are not in the release: top",
                    ]
                    #expect(reasons == refused)
                    let ended = try await Fleet.Application.Stage().run(
                        [
                            "release", "plan", "--list", "\(root)/next.json", "--measured", "\(root)/next.json", "--ready", "\(root)/ready.json",
                            "--into", "\(root)/said", "--site", "\(root)/site", "--catalogue", "\(root)/packages.json", "--interfaces", "\(root)/interfaces",
                        ],
                        exit: 1
                    )
                    let said = ["low: 0.2.0 breaks 0.1.0; outside rule-codes, these take it: apple/x"] + refused + ["the release may not start, for 2 reasons"]
                    #expect(ended.out == said.joined(separator: "\n") + "\n")
                }
            }

            @Test
            func `a breaking release is refused while a package that takes it is no row`() async throws {
                try await Self.released { root in
                    let reasons = try await Self.planned(["low": "0.2.0"], released: ["middle", "top"], in: root)
                    #expect(reasons == ["low: 0.2.0 breaks 0.1.0, and these take it and are not in the release: middle"])
                }
            }
        }
    }
#endif
