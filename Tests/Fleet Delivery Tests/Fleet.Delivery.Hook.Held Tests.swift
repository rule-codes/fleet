#if Command && !os(Windows)
    import File_System
    import Guidance
    import Fleet
    import Fleet_Checkout
    import Fleet_Checkout_Answer
    @testable import Fleet_Delivery
    import Fleet_Hook
    import Fleet_Shell_Test_Support
    import Testing

    extension Fleet.Delivery.Hook.Held {
        @Suite struct Test {
            typealias Fixture = Fleet.Delivery.Fixture

            static let worded = Fixture.part("arch/S1", Fixture.data, guide: "arch", home: false, words: [".filter"])

            @Test func `home parts hold once, and a second write with no word is not held`() throws {
                let fixture = try Fixture()
                let answer = Fixture.table([Fixture.part("arch", Fixture.long), Fixture.part("arch/K3", Fixture.guide, guide: "arch")])
                let hook = fixture.hook { _ in answer }
                #expect(Fixture.held(hook.answer(fixture.writes("let a = 1"))) != nil)
                #expect(hook.answer(fixture.writes("let b = 2", to: "Sources/Shop/B.swift")) == nil)
            }

            @Test(arguments: ["Write", "Edit", "MultiEdit"])
            func `a word in the text being written brings its part once more`(tool: Swift.String) throws {
                let fixture = try Fixture()
                let answer = Fixture.table([Fixture.part("arch", Fixture.long), Self.worded])
                let hook = fixture.hook { _ in answer }
                let first = try #require(Fixture.held(hook.answer(fixture.writes("let a = 1"))))
                #expect(!first.contains(Fixture.data))
                let second = try #require(Fixture.held(hook.answer(fixture.writes("rows.filter { $0 }", tool: tool))))
                #expect(second.contains(Fixture.data) && !second.contains("# arch,"))
                #expect(hook.answer(fixture.writes("rows.filter { $0 }", tool: tool)) == nil)
            }

            @Test func `a word in the file on disk brings its part, for a shell write too`() throws {
                let fixture = try Fixture()
                try fixture.scratch.make("shop/Sources/Shop/A.swift", "let a = rows.filter { $0 }")
                let hook = fixture.hook { _ in Fixture.table([Self.worded]) }
                #expect(Fixture.held(hook.answer(fixture.bash("sed -i s/a/b/ Sources/Shop/A.swift")))?.contains(Fixture.data) == true)
            }

            @Test func `a new file that a command writes is read from the command, and a file on disk is not`() throws {
                let fixture = try Fixture()
                try fixture.scratch.make("shop/Sources/Shop/A.swift", "let a = 1")
                let hook = fixture.hook { _ in Fixture.table([Self.worded]) }
                #expect(hook.answer(fixture.bash("grep .filter Sources; sed -i s/a/b/ Sources/Shop/A.swift")) == nil)
                let new = fixture.bash("cat > Sources/Shop/New.swift <<'EOF'\nlet a = rows.filter { $0 }\nEOF")
                #expect(Fixture.held(hook.answer(new))?.contains(Fixture.data) == true)
            }

            @Test func `a part by word brings its guide, which stands first`() throws {
                let fixture = try Fixture()
                let answer = Fixture.table([
                    Fixture.part("sql", Fixture.guide, home: false),
                    Fixture.part("sql/QF1", Fixture.long, guide: "sql", home: false, words: [".where"]),
                ])
                let hook = fixture.hook { _ in answer }
                #expect(hook.answer(fixture.writes("let a = 1", to: "Tests/Shop Tests/A.swift")) == nil)
                let text = try #require(Fixture.held(hook.answer(fixture.writes("Order.where { $0.done }", to: "Tests/Shop Tests/A.swift"))))
                let lines = text.split(separator: "\n")
                let guide = try #require(lines.firstIndex { $0.hasPrefix("# sql,") })
                let part = try #require(lines.firstIndex { $0.hasPrefix("# sql/QF1,") })
                #expect(guide < part)
            }

            @Test func `a judgement that a part names comes after it, once, under a line that says so`() throws {
                let fixture = try Fixture()
                let n7 = "[N7]: Navigation state never lives in SQLite: what a launch restores is in scene storage."
                let s10 = "[S10]: An answer that can grow has its bound in the contract, and the statement holds it."
                let answer = Fixture.table(
                    [
                        Fixture.part("sql", Fixture.guide, names: ["S10", "N7"]),
                        Fixture.part("arch/S1", Fixture.data + "\n" + s10, guide: "arch", names: ["N7"]),
                    ],
                    named: [("N7", n7), ("S10", s10)]
                )
                let hook = fixture.hook { _ in answer }
                let text = try #require(Fixture.held(hook.answer(fixture.writes("let a = 1"))))
                let lines = text.split(separator: "\n", omittingEmptySubsequences: false)
                #expect(lines.count { $0.contains("[N7]: ") } == 1)
                #expect(lines.count { $0.contains("[S10]: ") } == 1)
                #expect(text.contains("[end of sql, version \(Fixture.version(Fixture.guide))]\n\nNamed above:\n\n- " + n7))
                #expect(hook.answer(fixture.writes("let b = 2", to: "Sources/Shop/B.swift")) == nil)
            }

            @Test func `a text that changed is shown again, and only that one`() throws {
                let fixture = try Fixture()
                var isChanged = false
                let hook = fixture.hook { _ in
                    Fixture.table([Fixture.part("a", Fixture.long), Fixture.part("b", isChanged ? Fixture.data : Fixture.guide)])
                }
                #expect(Fixture.held(hook.answer(fixture.writes("let a = 1"))) != nil)
                isChanged = true
                hook.store.remove(File.Path(checking: fixture.root + "/answers"))
                let text = try #require(Fixture.held(hook.answer(fixture.writes("let a = 1"))))
                #expect(text.contains(Fixture.data) && !text.contains("# a,"))
            }

            @Test func `past the limit the hold says that more comes, and that parts were left out`() throws {
                let fixture = try Fixture()
                let big = Swift.String(repeating: "x", count: 15_000)
                let hook = fixture.hook { _ in Fixture.table([Fixture.part("a", big), Fixture.part("b", big)], past: 2) }
                let first = try #require(Fixture.held(hook.answer(fixture.writes("let a = 1"))))
                #expect(first.contains("More fits than one hold carries and comes with the next write: b."))
                #expect(first.contains("rule.codes left 2 parts out of its answer"))
                let second = try #require(Fixture.held(hook.answer(fixture.writes("let a = 1"))))
                #expect(second.contains("# b,") && !second.contains("More fits") && !second.contains("left 2 parts"))
            }

            @Test func `a part by word that the limit cut comes with the next write, whose text has no word`() throws {
                let fixture = try Fixture()
                let big = Swift.String(repeating: "x", count: 15_000)
                let hook = fixture.hook { _ in
                    Fixture.table([Fixture.part("a", big), Fixture.part("b", big, guide: "a", home: false, words: [".filter"])])
                }
                let first = try #require(Fixture.held(hook.answer(fixture.writes("rows.filter { $0 }"))))
                #expect(first.contains("comes with the next write: b."))
                #expect(Fixture.held(hook.answer(fixture.writes("let a = 1")))?.contains("# b,") == true)
                #expect(hook.answer(fixture.writes("let a = 1")) == nil)
            }

            @Test func `the whole text of a hold, with one part and with two`() throws {
                let guide = Guidance.Fitting(id: "sql", text: "\n\n" + Fixture.guide + "\n\n", facts: ["one", "two"])
                let named = Guidance.Fitting(id: "N7", text: "[N7]: named", facts: [])
                let one = Fleet.Delivery.Hook.Held(part: .init(guide), named: [named])
                #expect(
                    Fleet.Delivery.Hook.message([one], age: .seconds(7_199)) == """
                        Nothing is forbidden and nothing went wrong. rule.codes has a text that fits what you are about to write, and this call was held \
                        once so that you read it first; nothing of the call has run, but calls sent beside it did, without its change. Read, then adjust \
                        the call where the text asks for it, or send the same call again if it already follows it. The same text does not hold you again. \
                        This is routine and needs no report.
                        The host did not answer: this is the copy of 1 hours ago.

                        # sql, version \(guide.version)

                        Fits because: one, two.

                        \(Fixture.guide)

                        [end of sql, version \(guide.version)]

                        Named above:

                        - [N7]: named
                        """
                )
                let judgement = Fleet.Delivery.Hook.Held(part: .init(.init(id: "S1", text: Fixture.data + "\n", facts: ["one"])), named: [named])
                #expect(
                    Fleet.Delivery.Hook.message([judgement, judgement], age: nil) == """
                        Nothing is forbidden and nothing went wrong. rule.codes has 2 texts that fit what you are about to write, and this call was held \
                        once so that you read them first; nothing of the call has run, but calls sent beside it did, without its change. Read, then adjust \
                        the call where the texts ask for it, or send the same call again if it already follows them. The same text does not hold you again. \
                        This is routine and needs no report.

                        # Judgements that fit, which no lint checks

                        - \(Fixture.data)
                        - \(Fixture.data)

                        Named above:

                        - [N7]: named
                        - [N7]: named
                        """
                )
            }

            @Test func `the judgements of a text are the lines that start with a name in brackets and a colon`() {
                let text = "[S1]: one\n[S2] two\nsee [S3]: three\n[S4]:\n[]: five\n[S6\n: six"
                #expect(Fleet.Checkout.Answer.Part(.init(id: "a", text: text, facts: [])).judgements == ["S1", "S4", ""])
            }

            @Test func `texts that fill the limit together come together, and one more letter comes with the next write`() throws {
                for (size, isCut) in [(Fleet.Delivery.limit - 15_000, false), (Fleet.Delivery.limit - 14_999, true)] {
                    let fixture = try Fixture()
                    let texts = [15_000, size].map { Swift.String(repeating: "x", count: $0) }
                    let hook = fixture.hook { _ in Fixture.table([Fixture.part("a", texts[0]), Fixture.part("b", texts[1])]) }
                    let text = try #require(Fixture.held(hook.answer(fixture.writes("let a = 1"))))
                    #expect(text.contains("More fits") == isCut)
                    #expect((hook.answer(fixture.writes("let a = 1")) != nil) == isCut)
                }
            }

            @Test func `a judgement that was shown keeps no other from being shown`() throws {
                let fixture = try Fixture()
                let s10 = "[S10]: An answer that can grow has its bound in the contract, and the statement holds it."
                let hook = fixture.hook { query in
                    query.contains("Other")
                        ? Fixture.table([Fixture.part("arch", Fixture.guide, names: ["S1", "S10"])], named: [("S1", Fixture.data), ("S10", s10)])
                        : Fixture.table([Fixture.part("S1", Fixture.data)])
                }
                #expect(Fixture.held(hook.answer(fixture.writes("let a = 1")))?.contains(Fixture.data) == true)
                let text = try #require(Fixture.held(hook.answer(fixture.writes("let a = 1", to: "Sources/Other/A.swift"))))
                #expect(text.contains(s10) && !text.contains(Fixture.data))
            }
        }
    }
#endif
