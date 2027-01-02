#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import JSON
    import Fleet
    import Fleet_Reason
    import Source
    import Source_Identity
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite(.instance, .hang) struct `Fleet.Application.Reasons.Question Tests` {
        typealias Question = Fleet.Application.Reasons.Question
        typealias Slug = Fleet::Fleet.Repository.Slug

        static let gone = Fleet.Error.unmeasured("no connection")

        static func entry(_ place: Swift.String, _ claim: Swift.String = "safe") -> Swift.String {
            #"{"place":"\#(place)","digest":"ab","claim":"\#(claim)","reason":"of \#(place)","job":7}"#
        }

        static func answer(_ reasons: [Swift.String: Swift.String], unknown: [Swift.String] = []) -> Swift.String {
            let rows =
                reasons.sorted { $0.key < $1.key }.map { #"{"repository":"\#($0)","known":true,"reasons":[\#($1)]}"# }
                + unknown.map { #"{"repository":"\#($0)","known":false,"reasons":[]}"# }
            return #"{"repositories":[\#(rows.joined(separator: ","))]}"#
        }

        static func stage(_ origins: [Swift.String: Swift.String]) async throws -> Fleet.Application.Stage {
            let stage = try Fleet.Application.Stage()
            for (folder, origin) in origins { _ = try await stage.repository("\(folder)", origin: origin) }
            return stage
        }

        static func question(_ stage: Fleet.Application.Stage, file: Swift.String = "", repository: Swift.String = "") -> Question {
            .init(command: "traps", root: "\(stage.root)/kit", build: ".build", file: file, repository: repository, claims: Fleet::Fleet.Reason.Claim.traps)
        }

        static func said(_ error: (any Swift.Error)?) -> Swift.String { error.map { "\($0)" } ?? "" }

        @Test func `the package and each package of the fleet below it are asked for once, each under the address it came from`() async throws {
            let stage = try await Self.stage([
                "kit": "git@github.com:rule-codes/kit.git", "low": "https://github.com/rule-interfaces/low", "outside": "https://github.com/swiftlang/swift-syntax.git",
            ])
            try stage.write("[\(Self.entry("below"))]", to: "outside/\(Fleet::Fleet.Reason.file)")
            var asked: [[Swift.String]] = []
            let below = ["low": "\(stage.root)/low", "swift-syntax": "\(stage.root)/outside"]
            let read = try await Self.question(stage).all(below: below) { slugs, _ async throws(Fleet.Error) in
                asked.append(slugs.map(\.description))
                return Self.answer(["rule-codes/kit": "\(Self.entry("p")),\(Self.entry("w", "lock"))", "rule-interfaces/low": Self.entry("q", "precondition")])
            }
            #expect(asked == [["rule-codes/kit", "rule-interfaces/low"]])
            #expect(read.own.map(\.place.name) == ["p"])
            #expect(read.below.mapValues { $0.map(\.place.name) } == ["low": ["q"], "swift-syntax": ["below"]])
        }

        @Test func `a name given takes the place of the origin, and without either the reasons are not read`() async throws {
            let stage = try await Self.stage(["kit": ""])
            var asked: [Swift.String] = []
            _ = try await Self.question(stage, repository: "rule-codes/buffer").own { slugs, _ async throws(Fleet.Error) in
                asked += slugs.map(\.description)
                return Self.answer(["rule-codes/buffer": ""])
            }
            #expect(asked == ["rule-codes/buffer"])
            let unnamed = await #expect(throws: Fleet.Error.self) { try await Self.question(stage).own { _, _ async throws(Fleet.Error) in "" } }
            #expect(Self.said(unnamed).contains("the reasons were not read: no origin names the repository of "))
            let odd = await #expect(throws: Fleet.Error.self) { try await Self.question(stage, repository: "buffer").own { _, _ async throws(Fleet.Error) in "" } }
            #expect(odd == .configuration("--repository buffer is no owner/name"))
        }

        @Test func `an entry counts whether the file of the package or the answer holds it`() async throws {
            let stage = try await Self.stage(["kit": "https://github.com/rule-codes/kit"])
            try stage.write("[\(Self.entry("file")), \(Self.entry("both"))]", to: "kit/\(Fleet::Fleet.Reason.file)")
            let read = try await Self.question(stage).own { _, _ async throws(Fleet.Error) in Self.answer(["rule-codes/kit": "\(Self.entry("both")),\(Self.entry("stated"))"]) }
            #expect(read.map(\.place.name) == ["both", "file", "stated"])
        }

        @Test func `without a connection the kept answer serves, and without one the reasons are not read`() async throws {
            let stage = try await Self.stage(["kit": "https://github.com/rule-codes/kit", "low": "https://github.com/rule-codes/low"])
            let question = Self.question(stage)
            let first = await #expect(throws: Fleet.Error.self) { try await question.own { _, _ async throws(Fleet.Error) in throw Self.gone } }
            #expect(Self.said(first).contains("the reasons were not read, and none are kept in \(stage.root)/kit/.build/reasons.json: "))
            _ = try await question.own { _, _ async throws(Fleet.Error) in Self.answer(["rule-codes/kit": Self.entry("p")]) }
            var waits: [Swift.UInt8] = [1]
            let kept = try await question.own { _, given async throws(Fleet.Error) in
                waits = given
                throw Self.gone
            }
            #expect(kept.map(\.place.name) == ["p"] && waits.isEmpty)
            let beyond = await #expect(throws: Fleet.Error.self) {
                try await question.all(below: ["low": "\(stage.root)/low"]) { _, _ async throws(Fleet.Error) in throw Self.gone }
            }
            #expect(Self.said(beyond).contains("the reasons were not read"))
        }

        @Test func `the moment of a kept answer is told`() async throws {
            let stage = try await Self.stage(["p": "https://github.com/rule-codes/kit"])
            let kept = #"{"repositories":[{"repository":"rule-codes/kit","known":true,"reasons":[],"read":"2027-01-01T05:00:00Z"}]}"#
            try stage.write(kept, to: "p/.build/reasons.json")
            try stage.tool("curl", "echo 'curl: (22) The requested URL returned error: 404' >&2; exit 22")
            let ended = try await stage.run("waivers", in: "p")
            #expect(ended.err.contains("rule codes waivers: the reasons are those kept from 2027-01-01T05:00:00Z, for rule.codes gave none now: "), "\(ended)")
            #expect(ended.out.contains("reasons that count: 0; that do not: 0"))
            Fleet.Application.Sweep.remove("\(stage.root)/p/.build/reasons.json")
            let neither = try await stage.run("waivers", exit: 2, in: "p")
            #expect(neither.err.contains("the reasons were not read") && neither.out.isEmpty, "\(neither)")
        }

        @Test func `a repository the answer does not know, or leaves out, is never one without reasons`() async throws {
            let stage = try await Self.stage(["kit": "https://github.com/rule-works/secret"])
            let unknown = await #expect(throws: Fleet.Error.self) {
                try await Self.question(stage).own { _, _ async throws(Fleet.Error) in Self.answer([:], unknown: ["rule-works/secret"]) }
            }
            #expect(Self.said(unknown).contains("the reasons were not read: rule.codes does not know rule-works/secret, or it is private and was asked for without a sign-in"))
            Fleet.Application.Sweep.remove("\(stage.root)/kit/.build/reasons.json")
            let lost = await #expect(throws: Fleet.Error.self) { try await Self.question(stage).own { _, _ async throws(Fleet.Error) in Self.answer([:]) } }
            #expect(Self.said(lost).contains("the answer leaves out rule-works/secret"))
        }

        @Test func `a saved answer or a list of reasons being tried is read in place of asking`() async throws {
            let stage = try await Self.stage(["kit": "https://github.com/rule-codes/kit", "low": "https://github.com/rule-codes/low"])
            let below = ["low": "\(stage.root)/low"]
            try stage.write(Self.answer(["rule-codes/kit": Self.entry("p"), "rule-codes/low": Self.entry("q")]), to: "answer.json")
            let saved = try await Self.question(stage, file: "\(stage.root)/answer.json").all(below: below) { _, _ async throws(Fleet.Error) in throw Self.gone }
            #expect(saved.own.map(\.place.name) == ["p"] && saved.below["low"]?.map(\.place.name) == ["q"])
            #expect(try !stage.exists("kit/.build/reasons.json"))

            try stage.write("[\(Self.entry("tried"))]", to: "kit/tried.json")
            let tried = try await Self.question(stage, file: "tried.json").own { _, _ async throws(Fleet.Error) in throw Self.gone }
            #expect(tried.map(\.place.name) == ["tried"])

            let signed = #"{"counted":1,"reasons":[{"repository":"rule-codes/kit","check":"traps","place":"s","digest":"ab","claim":"safe","text":"t","writer":{"job":3}}],"left":LEFT}"#
            try stage.write(signed.replacing("LEFT", with: "0"), to: "signed.json")
            let answered = try await Self.question(stage, file: "\(stage.root)/signed.json").own { _, _ async throws(Fleet.Error) in throw Self.gone }
            #expect(answered.map(\.place.name) == ["s"])
            try stage.write(signed.replacing("LEFT", with: "4"), to: "signed.json")
            let cut = #expect(throws: Fleet.Error.self) { try Self.question(stage, file: "\(stage.root)/signed.json").given() }
            #expect(Self.said(cut).contains("4 more were left out of the answer"))
            try stage.write("{}", to: "odd.json")
            #expect(throws: Fleet.Error.self) { try Self.question(stage, file: "\(stage.root)/odd.json").given() }
        }

        @Test func `the question goes to curl over its standard input, with the identity token of the run where there is one`() async throws {
            let stage = try Fleet.Application.Stage()
            try stage.tool("curl", "cat >> '\(stage.root)/given'; case \"$*\" in *audience=*) echo '{\"value\":\"signed\"}';; *) echo '{\"repositories\":[]}';; esac")
            await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try Fleet.Application.Stage.enter(root)
                    let variables = ["ACTIONS_ID_TOKEN_REQUEST_URL": "https://token.example/?a=1", "ACTIONS_ID_TOKEN_REQUEST_TOKEN": "asking"]
                    let none = try await Fleet.Application.Reasons.bearer(reading: { _ in nil })
                    #expect(none == nil)
                    let bearer = try await Fleet.Application.Reasons.bearer(reading: { variables[$0] })
                    #expect(bearer == "signed")
                    _ = try await Fleet.Application.Reasons.asked([.init(owner: "rule-codes", name: "kit")], bearer: bearer)
                }
            }
            let calls = try stage.calls
            #expect(calls.first?.hasSuffix("--config - https://token.example/?a=1&audience=https://rule.codes") == true, "\(calls)")
            #expect(calls.last?.hasSuffix("--config - https://rule.codes/hooks/census/reasons/statements") == true, "\(calls)")
            #expect(!calls.joined().contains("signed") && !calls.joined().contains("asking"))
            let given = try stage.text("given")
            #expect(given.contains("header = \"Authorization: Bearer asking\"\n") && given.contains("header = \"Authorization: Bearer signed\"\n"))
            #expect(given.contains(#"data = "{\"repositories\":[\"rule-codes/kit\"]}""#), "\(given)")
        }

        @Test func `a place without a reason is a row for census_verdict, each once`() throws {
            let rows = Fleet.Application.Reasons.rows([.init(name: "p", digest: "ab"), .init(name: "p", digest: "ab")], report: "waivers", of: .init(owner: "rule-codes", name: "kit"))
            #expect(rows == [#"{"report":"waivers","repository":"rule-codes/kit","path":"p","digest":"ab","verdict":"stands"}"#])
        }
    }
#endif
