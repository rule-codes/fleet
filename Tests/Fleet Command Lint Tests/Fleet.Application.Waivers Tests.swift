#if Command
    import Fleet_Command_Test_Support
    import Fleet_Reason
    import Source_Identity
    import Source
    import Source_Swift
    import Source_Swift_Safety
    import JSON
    import Path
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    #if !os(Windows)
        extension Fleet.Application.Waivers {
            @Suite(.instance) struct Test {
                static let text = "final class A: @unchecked Sendable {}\nnonisolated(unsafe) var b = 0\n"

                static func reasons(_ place: Source::Source.Swift.Safety.Waiver) -> Swift.String {
                    """
                    [{"place": "\(place.identity.name)", "digest": "\(place.identity.digest)", "claim": "lock", "reason": "one lock", "writer": 1},
                     {"place": "gone", "digest": "ab", "claim": "lock", "reason": "old", "writer": 1},
                     {"place": "elsewhere", "digest": "ab", "claim": "safe", "reason": "a trap's", "writer": 1}]
                    """
                }

                static func stage() async throws -> (Fleet.Application.Stage, [Source::Source.Swift.Safety.Waiver]) {
                    let stage = try Fleet.Application.Stage()
                    try stage.write(text, to: "p/Sources/A/A.swift")
                    try stage.write("let c = 0\n", to: "p/Sources/A/C.swift")
                    _ = try await stage.repository("p", origin: "https://github.com/rule-codes/p")
                    try stage.write(text, to: "p/Untracked.swift")
                    try stage.tool("curl", #"cat > /dev/null; echo '{"repositories":[{"repository":"rule-codes/p","known":true,"reasons":[]}]}'"#)
                    return (stage, Source::Source.Swift.Safety.Waiver.places(in: [.init(path: "Sources/A/A.swift", text: text)]))
                }

                @Test(.hang)
                func `each opt-out of a file git holds is a line, with its reason where one counts`() async throws {
                    let (stage, places) = try await Self.stage()
                    #expect(places.map(\.line) == [1, 2])
                    let bare = try await stage.run("waivers", in: "p").out.split(separator: "\n")
                    #expect(bare.last == "2 opt-outs in 2 files, 0 with a reason that counts")
                    try stage.write(Self.reasons(places[0]), to: "p/reasons.json")
                    let lines = try await stage.run("waivers", "--reasons", "reasons.json", in: "p").out.split(separator: "\n").map { $0.split(separator: "\t").map(Swift.String.init) }
                    try #require(lines.count == 5)
                    for (line, place) in zip(lines, places) {
                        #expect(line.prefix(4) == ["Sources/A/A.swift:\(place.line)", place.kind.rawValue, place.identity.name, "\(place.identity.digest)"])
                    }
                    #expect(lines[0].last?.contains("one lock") == true)
                    #expect(lines[2] == ["reason that does not count", "gone", "ab", "its code changed or is gone", "old"])
                    #expect(lines[3] == ["reasons that count: 1; that do not: 1 (1: its code changed or is gone)"])
                    #expect(lines[4] == ["2 opt-outs in 2 files, 1 with a reason that counts"])
                }

                @Test(.hang)
                func `json gives one line per place, then the reasons that do not count and the numbers`() async throws {
                    let (stage, places) = try await Self.stage()
                    try stage.write(Self.reasons(places[0]), to: "p/reasons.json")
                    let objects = try await stage.run("waivers", "--json", "--reasons", "reasons.json", in: "p").out.split(separator: "\n").map { try JSON.parse(Swift.String($0)) }
                    try #require(objects.count == 4)
                    for (object, place) in zip(objects, places) {
                        let said = ["state", "check", "kind", "file", "subject", "code", "place", "digest"].map { Swift.String(object[$0]) }
                        #expect(said == ["place", "waivers", place.kind.rawValue, "Sources/A/A.swift", place.subject, place.text, place.identity.name, "\(place.identity.digest)"])
                        #expect(Swift.Int(object["line"]) == place.line)
                        #expect(Swift.Bool(object["shared"]) == nil)
                        #expect(Swift.String(object["fault"]).isEmpty)
                    }
                    #expect(objects.prefix(2).map { Swift.String($0["list"]) } == ["reasoned", "unreasoned"])
                    #expect(objects.prefix(2).map { Swift.String($0["claim"]) } == ["lock", ""])
                    #expect(objects.prefix(2).map { Swift.String($0["reason"]) } == ["one lock", ""])
                    #expect(Swift.String(objects[2]["cause"]) == "its code changed or is gone")
                    #expect(Swift.Int(objects[3]["places"]) == 2)
                    #expect(["reasoned", "unreasoned"].map { Swift.Int(objects[3]["places per list"][$0]) } == [1, 1])
                    #expect(Swift.Int(objects[3]["reasons that count"]) == 1)
                    #expect(Swift.Int(objects[3]["reasons that do not count"]) == 1)
                }

                @Test(.hang)
                func `two places with one digest are both printed and marked shared`() async throws {
                    let (stage, _) = try await Self.stage()
                    let twice = "#if A\nnonisolated(unsafe) var b = 0\n#else\nnonisolated(unsafe) var b = 0\n#endif\n"
                    try stage.write(twice, to: "p/Sources/A/A.swift")
                    let places = Source::Source.Swift.Safety.Waiver.places(in: [.init(path: "Sources/A/A.swift", text: twice)])
                    try #require(places.count == 2 && places[0].identity == places[1].identity)
                    let objects = try await stage.run("waivers", "--json", in: "p").out.split(separator: "\n").map { try JSON.parse(Swift.String($0)) }
                    try #require(objects.count == 3)
                    #expect(objects.prefix(2).map { Swift.Bool($0["shared"]) } == [true, true])
                    #expect(objects.prefix(2).map { Swift.Int($0["line"]) } == [2, 4])
                    #expect(Swift.Int(objects[2]["places"]) == 2)
                }

                @Test(.hang)
                func `the rows of the places without a reason are all that is printed`() async throws {
                    let (stage, places) = try await Self.stage()
                    try stage.write(Self.reasons(places[0]), to: "p/reasons.json")
                    let rows = try await stage.run("waivers", "--state", "--reasons", "reasons.json", in: "p").out
                    let (name, digest) = (places[1].identity.name, places[1].identity.digest)
                    #expect(rows == #"{"report":"waivers","repository":"rule-codes/p","path":"\#(name)","digest":"\#(digest)","verdict":"stands"}"# + "\n")
                }

                @Test(.hang)
                func `a folder that is no checkout is an error`() async throws {
                    let stage = try Fleet.Application.Stage()
                    let ended = try await stage.run("waivers", exit: 2, environment: ["GIT_CEILING_DIRECTORIES": stage.root])
                    #expect(ended.out.isEmpty)
                    #expect(ended.err.hasPrefix("rule codes waivers: "))
                    #expect(ended.err.contains("git ls-files failed: "))
                }
            }
        }
    #endif
#endif
