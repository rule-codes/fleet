#if Command
    import Fleet
    import Fleet_Readme
    import Testing

    @Suite struct `Fleet.Readme.Finding Tests` {
        typealias Finding = Fleet.Readme.Finding

        @Test func `each finding says what is wrong and what to do`() {
            let lost = "but an earlier version held one;"
            let back = "`rule codes readme --write` puts it back word for word."
            #expect(Finding.differs.message == "README.md is not the README `rule codes readme` writes; write it with the generator.")
            #expect(
                Finding.interfaceStale.message
                    == "rule.codes' interface record is of a commit with other sources, so the README is not compared with it; "
                    + "the next sweep records the interface of this one."
            )
            #expect(Finding.lost(.leftOut).message == "README.md has no `## Left out` section, \(lost) what a package leaves out stays stated. \(back)")
            #expect(Finding.lost(.notice).message == "README.md has no `## Notice` section, \(lost) a third-party licence notice stays. \(back)")
        }

        @Test func `at most three lines are shown, each cut at 60 characters, and the rest are counted`() {
            #expect(Finding.shown(["a", "b", "c"]) == "`a`, `b`, `c`")
            #expect(Finding.shown(["a", "b", "c", "d", "e"]) == "`a`, `b`, `c` and 2 more lines")
            #expect(Finding.shown([Swift.String(repeating: "x", count: 61)]) == "`" + Swift.String(repeating: "x", count: 60) + "`")
        }

        @Test func `a fence closes with its own mark, at least as long, and blanks alone behind it`() {
            func held(_ lines: Swift.String...) -> [Swift.Bool] {
                var fence = Fleet.Readme.Fence()
                return lines.map { fence.holds($0[...]) }
            }
            #expect(held("```swift", "a", "``` \t", "b") == [true, true, true, false])
            #expect(held("````", "```", "~~~~", "```` x", "````", "b") == [true, true, true, true, true, false])
            #expect(held("   ```", "a", "   ```", "b") == [true, true, true, false])
            #expect(held("    ```", "``", "``` a`b", "") == [false, false, false, false])
            #expect(held("~~~ a`b", "~~~", "b") == [true, true, false])
        }

        @Test func `an item of a generated section with anything beside it is a person's text`() {
            func handwritten(_ section: Swift.String, _ lines: Swift.String...) -> [Swift.String] {
                Fleet.Readme.handwritten(in: "# p\n\n\(section)\n\n" + lines.joined(separator: "\n") + "\n")
            }
            #expect(handwritten("## Products", "- `A` (library)", "- ``B`c`` (library)", "- `C`", "- `D", "- E", "- `F` (a b c)", "- `G` (1)") == ["- `D", "- E", "- `F` (a b c)", "- `G` (1)"])
            #expect(handwritten("## Interface", "### A", "- `A` (struct)", "A.") == ["A."])
            #expect(handwritten("## Operations", "### `A`", "### A", "- `f()`", "- `f()`: `GET /`", "- `f()`: GET", "F.") == ["### A", "- `f()`: GET", "F."])
            #expect(handwritten("## Platforms", "- macOS 26.1", "- macOS, 26") == ["- macOS, 26"])
            #expect(handwritten("## Later documents", "- Follows A: b", "- Does not follow A: b", "- A") == ["- A"])
        }
    }
#endif
