#if Command && !os(Windows)
    import File_System
    import Guidance
    import Kernel
    import Rule
    import Rule_Checkout
    import Rule_Checkout_Answer
    @testable import Rule_Delivery
    import Rule_Hook
    import Rule_Shell
    import Testing
    import Time

    extension Rule.Delivery.Hook {
        @Suite struct Test {
            typealias Fixture = Rule.Delivery.Fixture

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
                #expect(hook.answer(fixture.write()) == .noted(Rule.Delivery.Hook.missing))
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
                #expect(Rule.Shell.Disk.text(fixture.root + "/record") == "sql \(Fixture.version(Fixture.long)) delivered\n")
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
                let slug = try #require(Rule.Repository.Slug("rule-codes/shop"))
                let old = try Rule.Checkout.Answer(
                    Fixture.served([:], unknown: "[\"rule-codes-forks\",\"rule-codes-forks/F1-F14\",\"rule-codes-architecture/R11\"]")
                )
                #expect(old.unjudged.map(\.classes) == [[], [], []])
                #expect(
                    Rule.Checkout.Answer.Unjudged.message(old.unjudged, repository: slug)
                        == "Not judged, because census states no class for rule-codes/shop publicly: rule-codes-forks with /F1-F14, rule-codes-architecture/R11. "
                        + "If this repository is one of those, ask the signed-in rule.codes tool guidance with the same facts."
                )
                let new = try Rule.Checkout.Answer(Fixture.served([:], unknown: Fixture.unknown))
                #expect(new.unjudged.map(\.classes) == [["statute", "statuteComposition"], ["application"], ["fork"], ["fork"]])
                #expect(Rule.Checkout.Answer.Unjudged.message(new.unjudged, repository: slug) == Self.paragraph)
            }

            @Test func `parts that fit different classes are named apart`() throws {
                let slug = try #require(Rule.Repository.Slug("a/b"))
                let parts = [Rule.Checkout.Answer.Unjudged(id: "forks", classes: ["fork"]), .init(id: "forks/F1", classes: ["film"])]
                #expect(Rule.Checkout.Answer.Unjudged.message(parts, repository: slug)?.contains(": forks (fits a fork), forks/F1 (fits a film). ") == true)
            }

            @Test(arguments: ["statuteComposition", "statute-composition"])
            func `a class is written with its words apart`(name: Swift.String) throws {
                let slug = try #require(Rule.Repository.Slug("a/b"))
                let message = Rule.Checkout.Answer.Unjudged.message([.init(id: "R11", classes: [name])], repository: slug)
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
                var clock = Time.Instant(secondsSinceUnixEpoch: 0)
                var asked = 0
                let hook = fixture.hook(now: { clock }) { _ in
                    clock = clock + .seconds(2)
                    asked += 1
                    return Fixture.served([:])
                }
                let line = "No text came for rule-codes/shop (C); rule-codes/shop (D): the host did not answer in time. `rule codes context` prints it."
                #expect(hook.answer(try fixture.four()) == .noted(line))
                #expect(asked == 2)
            }

            @Test func `a held text names the packages the time did not reach`() throws {
                let fixture = try Fixture()
                var clock = Time.Instant(secondsSinceUnixEpoch: 0)
                let hook = fixture.hook(now: { clock }) { _ in
                    clock = clock + .seconds(4)
                    return Fixture.served(["sql": Fixture.long])
                }
                let text = try #require(Fixture.held(hook.answer(try fixture.four())))
                #expect(text.hasSuffix(Rule.Delivery.Hook.unreached(["rule-codes/shop (B)", "rule-codes/shop (C)", "rule-codes/shop (D)"])))
            }
        }
    }
#endif
