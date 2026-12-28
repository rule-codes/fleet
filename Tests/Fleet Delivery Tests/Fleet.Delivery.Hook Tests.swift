#if Command && !os(Windows)
    import File_System
    import Guidance
    import JSON
    import Kernel
    import Fleet
    import Fleet_Checkout
    import Fleet_Checkout_Answer
    @testable import Fleet_Delivery
    import Fleet_Hook
    import Fleet_Shell
    import Fleet_Shell_Test_Support
    import Testing
    import Time

    extension Fleet.Delivery.Hook {
        @Suite struct Test {
            typealias Fixture = Fleet.Delivery.Fixture

            static let paragraph =
                "Not judged, because census states no class for rule-codes/shop publicly: rule-codes-architecture/R11 (fits a statute or a statute composition), "
                + "rule-codes-architecture/LG1-LG3 (fits an application), rule-codes-forks with /F1-F14 (fits a fork). "
                + "If this repository is one of those, ask the signed-in rule.codes tool guidance with the same facts."

            @Test func `once per session and per subagent, and again after a summary`() throws {
                let fixture = try Fixture()
                let hook = fixture.hook { _ in Fixture.served(["sql": Fixture.long]) }
                let text = try #require(Fixture.held(hook.answer(fixture.write())))
                #expect(text.hasPrefix("Nothing is forbidden and nothing went wrong. rule.codes has"))
                #expect(text.contains(Fixture.long) && text.contains("[end of sql, version \(Fixture.version(Fixture.long))]"))
                #expect(hook.answer(fixture.write()) == nil)
                #expect(Fixture.held(hook.answer(fixture.write(agent: "a"))) != nil)
                #expect(hook.answer(fixture.write("PostCompact")) == nil)
                #expect(hook.answer(fixture.write(agent: "a")) == nil)
                #expect(Fixture.held(hook.answer(fixture.write())) != nil)
            }

            @Test func `another area brings only what is new`() throws {
                let fixture = try Fixture()
                let hook = fixture.hook { query in
                    query.contains("Feature") ? Fixture.served(["shape": Fixture.long, "sql": Fixture.long]) : Fixture.served(["sql": Fixture.long])
                }
                #expect(Fixture.held(hook.answer(fixture.write())) != nil)
                let text = try #require(Fixture.held(hook.answer(fixture.write(target: "Shop Feature"))))
                #expect(text.contains("# shape,") && !text.contains("# sql,"))
            }

            @Test(arguments: [nil, "", "<html>"] as [Swift.String?])
            func `a silent host or a broken answer lets the write through, with one notice`(answer: Swift.String?) throws {
                let fixture = try Fixture()
                let hook = fixture.hook { _ in answer }
                #expect(hook.answer(fixture.write()) == .noted(Fleet.Delivery.Hook.missing))
                #expect(hook.answer(fixture.write()) == nil)
            }

            @Test func `an answer without texts says nothing, and a store that cannot be written holds nothing`() throws {
                let fixture = try Fixture()
                #expect(fixture.hook { _ in Fixture.served([:]) }.answer(fixture.write()) == nil)
                let hook = fixture.hook(root: "/dev/null/x") { _ in Fixture.served(["sql": Fixture.long]) }
                #expect(Fixture.held(hook.answer(fixture.write())) == nil)
            }

            @Test func `the kept copy answers for a silent host, with its age`() throws {
                let fixture = try Fixture()
                #expect(Fixture.held(fixture.hook { _ in Fixture.served(["sql": Fixture.long]) }.answer(fixture.write())) != nil)
                let later = fixture.hook(now: { Time.Instant.realtime() + .seconds(7_300) }) { _ in nil }
                let text = try #require(Fixture.held(later.answer(fixture.write(agent: "b"))))
                #expect(text.contains("copy of 2 hours ago"))
            }

            @Test func `off is silent, on speaks`() throws {
                let fixture = try Fixture()
                let hook = fixture.hook { _ in Fixture.served(["sql": Fixture.long]) }
                hook.store.off()
                #expect(hook.answer(fixture.write()) == nil)
                hook.store.on()
                #expect(Fixture.held(hook.answer(fixture.write())) != nil)
            }

            @Test func `more than one refusal carries comes with the next write, and nothing is lost`() throws {
                let fixture = try Fixture()
                let big = Swift.String(repeating: "x", count: 15_000)
                let hook = fixture.hook { _ in Fixture.served(["a": big, "b": big, "c": big]) }
                #expect((0..<4).map { _ in Fixture.held(hook.answer(fixture.write())) == nil } == [false, false, false, true])
            }

            @Test func `a text turned back shows the version before it until the host serves another`() throws {
                let fixture = try Fixture()
                let store = fixture.hook { _ in nil }.store
                func part(_ text: Swift.String) -> Guidance.Fitting { .init(id: "sql", text: text, facts: []) }
                #expect(store.back("sql") == nil)
                #expect(store.current(part("one")).text == "one")
                #expect(store.current(part("two")).text == "two")
                #expect(store.back("sql") == part("one").version)
                #expect(store.current(part("two")).text == "one")
                #expect(store.current(part("three")).text == "three")
            }

            @Test func `the record holds the text, its version and whether it was delivered`() throws {
                let fixture = try Fixture()
                #expect(fixture.hook { _ in Fixture.served(["sql": Fixture.long]) }.answer(fixture.write()) != nil)
                #expect(Fleet.Shell.Disk.text(File.Path(checking: fixture.root + "/record")) == "sql \(Fixture.version(Fixture.long)) delivered\n")
                #expect(try File(try File.Path(fixture.root + "/record")).stat.permissions == .init(rawValue: 0o600))
            }

            @Test func `judgements stand in one list without a heading each, after the guides`() throws {
                let fixture = try Fixture()
                let judgement = "[S1]: Whatever SQL can do, SQL does, in the statement itself."
                let hook = fixture.hook { _ in Fixture.served(["S1": judgement, "sql": Fixture.long]) }
                let text = try #require(Fixture.held(hook.answer(fixture.write())))
                #expect(text.hasSuffix("# Judgements that fit, which no lint checks\n\n- " + judgement))
                #expect(!text.contains("# S1, version"))
            }

            @Test func `unjudged parts are read as ids and as objects with classes`() throws {
                let slug = try #require(Fleet.Repository.Slug("rule-codes/shop"))
                let old = try Fleet.Checkout.Answer(
                    Fixture.served([:], unknown: "[\"rule-codes-forks\",\"rule-codes-forks/F1-F14\",\"rule-codes-architecture/R11\"]")
                )
                #expect(old.unjudged.map(\.classes) == [[], [], []])
                #expect(
                    Fleet.Checkout.Answer.Unjudged.message(old.unjudged, repository: slug)
                        == "Not judged, because census states no class for rule-codes/shop publicly: rule-codes-forks with /F1-F14, rule-codes-architecture/R11. "
                        + "If this repository is one of those, ask the signed-in rule.codes tool guidance with the same facts."
                )
                let new = try Fleet.Checkout.Answer(Fixture.served([:], unknown: Fixture.unknown))
                #expect(new.unjudged.map(\.classes) == [["statute", "statuteComposition"], ["application"], ["fork"], ["fork"]])
                #expect(Fleet.Checkout.Answer.Unjudged.message(new.unjudged, repository: slug) == Self.paragraph)
            }

            @Test func `parts that fit different classes are named apart`() throws {
                let slug = try #require(Fleet.Repository.Slug("a/b"))
                let parts = [Fleet.Checkout.Answer.Unjudged(id: "forks", classes: ["fork"]), .init(id: "forks/F1", classes: ["film"])]
                #expect(Fleet.Checkout.Answer.Unjudged.message(parts, repository: slug)?.contains(": forks (fits a fork), forks/F1 (fits a film). ") == true)
            }

            @Test(arguments: ["statuteComposition", "statute-composition"])
            func `a class is written with its words apart`(name: Swift.String) throws {
                let slug = try #require(Fleet.Repository.Slug("a/b"))
                let message = Fleet.Checkout.Answer.Unjudged.message([.init(id: "R11", classes: [name])], repository: slug)
                #expect(message?.contains("R11 (fits a statute composition). ") == true)
            }

            @Test func `a held text ends with what was not judged, once`() throws {
                let fixture = try Fixture()
                let hook = fixture.hook { query in
                    Fixture.served(query.contains("Feature") ? ["shape": Fixture.long] : ["sql": Fixture.long], unknown: Fixture.unknown)
                }
                let text = try #require(Fixture.held(hook.answer(fixture.write())))
                #expect(text.hasSuffix("[end of sql, version \(Fixture.version(Fixture.long))]\n\n" + Self.paragraph))
                #expect(hook.answer(fixture.write()) == nil)
                #expect(Fixture.held(hook.answer(fixture.write(target: "Shop Feature")))?.contains("Not judged") == false)
            }

            @Test func `with nothing held, what was not judged is one notice, and again after a summary`() throws {
                let fixture = try Fixture()
                let hook = fixture.hook { _ in Fixture.served([:], unknown: Fixture.unknown) }
                #expect(hook.answer(fixture.write()) == .noted(Self.paragraph))
                #expect(hook.answer(fixture.write()) == nil)
                #expect(hook.answer(fixture.write(agent: "a")) == .noted(Self.paragraph))
                #expect(hook.answer(fixture.write("PostCompact")) == nil)
                #expect(hook.answer(fixture.write()) == .noted(Self.paragraph))
            }

            @Test(arguments: [nil, "[]"] as [Swift.String?])
            func `an answer that leaves nothing unjudged says nothing of it`(unknown: Swift.String?) throws {
                let fixture = try Fixture()
                #expect(fixture.hook { _ in Fixture.served([:], unknown: unknown) }.answer(fixture.write()) == nil)
                let hook = fixture.hook { _ in Fixture.served(["sql": Fixture.long], unknown: unknown) }
                let text = try #require(Fixture.held(hook.answer(fixture.write(target: "Shop Store"))))
                #expect(text.hasSuffix("[end of sql, version \(Fixture.version(Fixture.long))]"))
            }

            @Test func `every package of one call is asked about`() throws {
                let fixture = try Fixture()
                let hook = fixture.hook { query in
                    Fixture.served(["part-" + (["A", "B", "C", "D"].first { query.contains("target=\($0)&") } ?? "none"): Fixture.long])
                }
                let text = try #require(Fixture.held(hook.answer(try fixture.four())))
                for name in ["A", "B", "C", "D"] { #expect(text.contains("# part-\(name),")) }
            }

            @Test func `a short part is left out and named, and the others are shown`() throws {
                let fixture = try Fixture()
                let hook = fixture.hook { _ in Fixture.served(["sql": Fixture.long, "stub": "Too short."]) }
                let text = try #require(Fixture.held(hook.answer(fixture.write())))
                #expect(text.contains("# sql,") && !text.contains("Too short."))
                #expect(text.hasSuffix("Left out, because its text is 40 characters or fewer: stub."))
                #expect(hook.answer(fixture.write(target: "Shop Feature")) == nil)
            }

            @Test func `an answer of one short part names it`() throws {
                let fixture = try Fixture()
                let hook = fixture.hook { _ in Fixture.served(["sql": ""]) }
                #expect(hook.answer(fixture.write()) == .noted("Left out, because its text is 40 characters or fewer: sql."))
                #expect(hook.answer(fixture.write()) == nil)
            }

            @Test func `slow answers end within the time limit, with one line`() throws {
                let fixture = try Fixture()
                var clock = Swift.Duration.zero
                var asked = 0
                let hook = fixture.hook(now: { Time.Instant(secondsSinceUnixEpoch: 0) + clock }) { _ in
                    clock += .seconds(2)
                    asked += 1
                    return Fixture.served([:])
                }
                let line = "No text came for rule-codes/shop (C); rule-codes/shop (D): the host did not answer in time. `rule codes context` prints it."
                #expect(hook.answer(try fixture.four()) == .noted(line))
                #expect(asked == 2)
            }

            @Test func `a held text names the packages the time did not reach`() throws {
                let fixture = try Fixture()
                var clock = Swift.Duration.zero
                let hook = fixture.hook(now: { Time.Instant(secondsSinceUnixEpoch: 0) + clock }) { _ in
                    clock += .seconds(4)
                    return Fixture.served(["sql": Fixture.long])
                }
                let text = try #require(Fixture.held(hook.answer(try fixture.four())))
                #expect(text.hasSuffix(Fleet.Delivery.Hook.unreached(["rule-codes/shop (B)", "rule-codes/shop (C)", "rule-codes/shop (D)"])))
            }

            @Test func `only a write in a session is answered, and the store forgets at its start`() throws {
                let fixture = try Fixture()
                let hook = fixture.hook { _ in Fixture.served(["sql": Fixture.long]) }
                #expect(hook.answer(fixture.write("PostToolUse")) == nil)
                let call = fixture.write()
                #expect(hook.answer(.init(session: nil, agent: nil, event: call.event, tool: call.tool, input: call.input, folder: call.folder)) == nil)
                #expect(Fixture.held(hook.answer(call)) != nil)
                #expect(hook.answer(fixture.write("SessionStart")) == nil)
                #expect(Fixture.held(hook.answer(call)) != nil)
            }

            @Test func `a tool that writes no file, and a call without its file, are not asked about`() throws {
                let fixture = try Fixture()
                let hook = fixture.hook { _ in Fixture.served(["sql": Fixture.long]) }
                func works(_ tool: Swift.String, _ input: [(Swift.String, JSON)], folder: File.Directory? = nil) -> [Fleet.Delivery.Work] {
                    hook.works(.init(session: "s", agent: nil, event: "PreToolUse", tool: tool, input: .object(input), folder: folder))
                }
                let file = JSON.string(fixture.scratch.package + "/Sources/Shop/New.swift")
                #expect(works("Write", [("file_path", file)]).count == 1)
                #expect(works("Read", [("file_path", file)]).isEmpty)
                #expect(works("Write", []).isEmpty)
                #expect(works("Bash", []).isEmpty)
                let relative = JSON.string(Swift.String(fixture.scratch.package.dropFirst()) + "/Sources/Shop/New.swift")
                #expect(works("Write", [("file_path", relative)]).map(\.files) == [[fixture.scratch.package + "/Sources/Shop/New.swift"]])
            }

            @Test(arguments: [
                ("echo x > Sources/Shop/New.swift", 1), ("sed -i s/a/b/ 'Sources/Shop SQL/Order.swift'", 1), ("rm 'Sources/Shop SQL/Order.swift'", 0),
                ("git checkout -- 'Sources/Shop SQL/Order.swift'", 0), ("cat 'Sources/Shop SQL/Order.swift'", 0), ("echo x > notes.txt", 0),
            ])
            func `a command that writes text is asked about, and one that removes or restores a file is not`(command: Swift.String, count: Swift.Int) throws {
                let fixture = try Fixture()
                #expect(fixture.hook { _ in nil }.works(fixture.bash(command)).count == count)
            }

            @Test func `a host that is silent is asked again after a minute, and a kept answer lasts an hour`() throws {
                let fixture = try Fixture()
                var asked = 0
                var later = Swift.Duration.zero
                var answer: Swift.String?
                let hook = fixture.hook(now: { Time.Instant.realtime() + later }) { _ in
                    asked += 1
                    return answer
                }
                _ = hook.answer(fixture.write())
                _ = hook.answer(fixture.write())
                #expect(asked == 1)
                later = .seconds(70)
                answer = Fixture.served(["sql": Fixture.long])
                #expect(Fixture.held(hook.answer(fixture.write())) != nil)
                #expect(asked == 2)
                later = .seconds(3_500)
                #expect(hook.answer(fixture.write()) == nil)
                #expect(asked == 2)
                later = .seconds(3_800)
                #expect(hook.answer(fixture.write()) == nil)
                #expect(asked == 3)
            }

            @Test(arguments: ["{\"parts\":[],\"past\":0}", "{\"release\":\"host 1\",\"parts\":[{\"id\":\"\",\"text\":\"x\",\"facts\":[]}],\"past\":0}"])
            func `an answer without its release or the name of a text is broken`(answer: Swift.String) throws {
                let fixture = try Fixture()
                #expect(fixture.hook { _ in answer }.answer(fixture.write()) == .noted(Fleet.Delivery.Hook.missing))
            }

            @Test func `sessions of two weeks and answers of a month ago are tidied away, once a day`() throws {
                let fixture = try Fixture()
                var later = Swift.Duration.zero
                let store = fixture.hook(now: { Time.Instant.realtime() + later }) { _ in nil }.store
                #expect(store.first("a", session: "s", agent: nil))
                store.write("x", store.file("answers", "one.json"))
                store.tidy()
                let day = 86_400
                let held = { [store.had("a", session: "s", agent: nil), Fleet.Shell.Disk.holds(store.file("answers", "one.json"))] }
                #expect(held() == [true, true])
                later = .seconds(13 * day)
                store.tidy()
                #expect(held() == [true, true])
                later = .seconds(15 * day)
                store.remove(store.file("tidied"))
                store.tidy()
                #expect(held() == [false, true])
                later = .seconds(31 * day)
                store.tidy()
                #expect(held() == [false, false])
                store.write("x", store.file("answers", "one.json"))
                later = .seconds(62 * day)
                store.write("", store.file("tidied"))
                later = .seconds(day / 2)
                store.tidy()
                #expect(Fleet.Shell.Disk.holds(store.file("answers", "one.json")))
            }

            @Test func `a store where nothing can be written gives nothing back`() throws {
                let store = Fleet.Delivery.Store(root: "/dev/null/x", now: Time.Instant.realtime)
                #expect(!store.made(store.file("a").map(File.Directory.init)))
                store.write("x", store.file("a"))
                store.record(.init(id: "a", text: "x", facts: []), isDelivered: true)
                store.remove(store.file("a"))
                store.tidy()
                #expect(!store.first("a", session: "s", agent: nil) && !store.had("a", session: "s", agent: nil))
                #expect(store.age(store.file("a")) == nil && store.isOlder(store.file("a"), than: .seconds(1)))
                #expect(Fleet.Shell.Disk.text(store.file("a")) == nil)
            }

            @Test func `a text is refused only in the version that was turned back`() throws {
                let fixture = try Fixture()
                let store = fixture.hook { _ in nil }.store
                func part(_ text: Swift.String) -> Guidance.Fitting { .init(id: "sql", text: text, facts: ["fact"]) }
                #expect(store.current(part("one")) == part("one"))
                #expect(store.current(part("one")) == part("one"))
                #expect(store.back("sql") == nil)
                #expect(store.current(part("two")) == part("two"))
                #expect(store.back("sql") != nil)
                #expect(store.current(part("two")) == part("one"))
            }

            @Test func `counts of left out parts are named each, and the largest ones too`() throws {
                #expect(Fleet.Delivery.Hook.beyond([]) == nil)
                #expect(Fleet.Delivery.Hook.beyond([.one]) == "rule.codes left 1 part out of its answer, which holds no more.")
                let fixture = try Fixture()
                let hook = fixture.hook { _ in "{\"release\":\"host 1\",\"parts\":[],\"past\":9223372036854775807}" }
                let count = "9223372036854775807 parts"
                #expect(
                    hook.answer(try fixture.four())
                        == .noted("rule.codes left \([count, count, count, count].joined(separator: " and ")) out of its answer, which holds no more.")
                )
                #expect(hook.answer(try fixture.four()) == nil)
            }

            @Test func `a missing answer is recorded as not delivered`() throws {
                let fixture = try Fixture()
                _ = fixture.hook { _ in nil }.answer(fixture.write())
                #expect(Fleet.Shell.Disk.text(File.Path(checking: fixture.root + "/record")) == "unknown \(Fixture.version("")) not delivered\n")
            }

            @Test(arguments: [("a-b", "an a b"), ("Fork", "a  fork"), ("fork", "a fork"), ("", "a ")])
            func `a class has its article`(name: Swift.String, words: Swift.String) throws {
                let slug = try #require(Fleet.Repository.Slug("a/b"))
                let message = Fleet.Checkout.Answer.Unjudged.message([.init(id: "R11", classes: [name])], repository: slug)
                #expect(message?.contains("R11 (fits \(words)). ") == true)
            }

            @Test func `a judgement stands under the text it is part of, and no other`() throws {
                let slug = try #require(Fleet.Repository.Slug("a/b"))
                let parts = ["forks", "forks/F1", "forks/F2", "forks/F1/a", "forksmith"].map { Fleet.Checkout.Answer.Unjudged(id: $0, classes: []) }
                #expect(
                    Fleet.Checkout.Answer.Unjudged.message(parts, repository: slug)?
                        .contains(": forks with /F1 and /F2 and /F1/a, forksmith. ") == true
                )
            }

            @Test func `the line for an answer that came too late names what it was for`() {
                #expect(Fleet.Delivery.Hook.unreached([]) == "No text came before this write: the host did not answer in time. `rule codes context` prints it.")
                #expect(
                    Fleet.Delivery.Hook.unreached(["a", "b"])
                        == "No text came for a; b: the host did not answer in time. `rule codes context` prints it."
                )
            }

            @Test func `a call that writes no Swift is let through in silence, and leaves no store`() throws {
                let fixture = try Fixture()
                let hook = fixture.hook { _ in nil }
                #expect(hook.answer(fixture.bash("ls")) == nil)
                #expect(!Fleet.Shell.Disk.isFolder(File.Path(checking: fixture.root)))
            }

            @Test func `the new text is read from the call of each tool that edits`() throws {
                func texts(_ tool: Swift.String, _ input: [(Swift.String, JSON)]) -> [Swift.String] {
                    Fleet.Delivery.Hook.texts(.init(session: "s", agent: nil, event: "PreToolUse", tool: tool, input: .object(input), folder: nil))
                }
                let edits = JSON.array(["a", "b"].map { .object([("new_string", .string($0))]) })
                #expect(texts("Write", [("content", .string("a"))]) == ["a"])
                #expect(texts("Edit", [("new_string", .string("a"))]) == ["a"])
                #expect(texts("MultiEdit", [("edits", edits)]) == ["a", "b"])
                #expect(texts("Bash", [("content", .string("a")), ("new_string", .string("a")), ("edits", edits)]).isEmpty)
                #expect(["Write", "Edit", "MultiEdit"].allSatisfy { texts($0, []).isEmpty })
            }

            @Test func `where a folder stands in the place of a file, the store leaves it`() throws {
                let store = try Fixture().hook { _ in nil }.store
                for name in ["record", "a"] { #expect(store.made(store.file(name, "inside").map(File.Directory.init))) }
                store.record(.init(id: "a", text: "x", facts: []), isDelivered: true)
                store.write("x", store.file("a"))
                #expect(["record", "a"].allSatisfy { Fleet.Shell.Disk.isFolder(store.file($0, "inside")) })
            }

            @Test func `the store is in the stated folder, else under the home folder`() {
                #expect(Fleet.Delivery.Store.root(stated: "/stated", home: "/home/a") == "/stated")
                #expect(Fleet.Delivery.Store.root(stated: nil, home: "/home/a") == "/home/a/.local/state/guidance-delivery")
            }

            @Test func `a write tidies the store, and marks the day`() throws {
                let fixture = try Fixture()
                let hook = fixture.hook { _ in nil }
                _ = hook.answer(fixture.write())
                #expect(Fleet.Shell.Disk.holds(hook.store.file("tidied")))
            }

            @Test func `a host that is silent for all the time it may take is not asked again in the same call`() throws {
                let fixture = try Fixture()
                var clock = Swift.Duration.zero
                var asked = 0
                let hook = fixture.hook(now: { Time.Instant(secondsSinceUnixEpoch: 0) + clock }) { _ in
                    asked += 1
                    guard asked == 1 else { return nil }
                    clock += Fleet.Delivery.time - Fleet.Delivery.patience
                    return Fixture.served([:])
                }
                _ = hook.answer(try fixture.four())
                #expect(asked == 2)
            }
        }
    }
#endif
