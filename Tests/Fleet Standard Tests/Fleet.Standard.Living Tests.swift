#if Command
    import Fleet
    import Fleet_Standard
    import Testing

    @Suite struct `Fleet.Standard.Living Tests` {
        typealias Standard = Fleet.Standard

        static let source = """
            <!DOCTYPE html><html><head><title w-nodev>A <b> title</title><link w-nohtml rel="x"></head><body>
            <h2 class="no-num no-toc" id="contents">Full table of contents</h2>
            <p>None.</p>
            <h2 split-filename="rows" id="rows">Rows</h2>
            <!-- <h3>Gone</h3> -->
            <h3>Is a "Row"
              [long]?</h3>
            <p>It is.</p>
            <h3 w-dev>A row for authors</h3>
            <div w-nohtml><div><h3>Nowhere</h3></div><h3>Nowhere else</h3></div>
            <table><tr><td w-dev>A cell<td>Another</table>
            <p>More.</p>
            <h3>The <code>Row&shy;Set</code> interface</h3>
            <pre><code class="abnf">row           = *cell end ; <span>the cells</span>
            cell          = &lt; any text >
                            ; cell = nothing
            row           =/ end</code></pre>
            <h2>Streams</h2>
            <h3>Is a row long</h3>
            <h4 id="text/row"><dfn>text/row</dfn></h4>
            <pre><code class="abnf">cell = 1*name</code><code class="idl">x = y</code></pre>
            <h3>Rows</h3>
            <p id="rows-2">A row.</p>
            <h2 id="index" class="no-num">Index</h2>
            <p>row</p>
            </body></html>
            """

        static func verdict(_ shown: [Standard.Clause.ID], _ omissions: [Standard.Omission]) -> Standard.Verdict {
            let entry = Standard.Shown(clauses: shown, tests: ["T.a()"])
            return .init(
                .init(document: .html, shown: [entry], omissions: omissions),
                text: source,
                evidence: .init(declared: ["Row.read()"], passed: ["T.a()"], executed: [entry: ["Row.read()": 1]])
            )
        }

        static func leaving(_ chapters: Swift.String..., for reason: Swift.String = "on purpose", detail: Swift.String = "Another part.") -> Standard.Omission {
            .init(clauses: chapters.map { .chapter($0) }, reason: reason, detail: detail)
        }

        @Test func `a section is named by its anchor or the one made of its heading, and a rule by its name in a block of grammar`() {
            let contents = Standard.Living(Self.source).contents
            #expect(
                contents.clauses.map(\.id.description) == [
                    "section is-a-row-long", "section the-row\u{AD}set-interface", "section text/row", "section rows-3", "rule row", "rule cell",
                ]
            )
            #expect(contents.clauses.map(\.title).prefix(1) == ["Is a \"Row\" [long]?"])
            #expect(contents.chapters == ["rows", "is-a-row-long", "the-row\u{AD}set-interface", "streams", "is-a-row-long-2", "text/row", "rows-3"])
        }

        @Test func `a clause knows the chapters around each place it stands`() {
            let clauses = Standard.Living(Self.source).contents.clauses
            #expect(clauses.first { $0.id == .section("text/row") }?.chapters == [["streams", "is-a-row-long-2", "text/row"]])
            #expect(clauses.last?.chapters == [["rows", "the-row\u{AD}set-interface"], ["streams", "is-a-row-long-2", "text/row"]])
        }

        @Test func `a text without a heading has no clause`() {
            #expect(Standard.Living("<p>A row.</p><pre><code class=abnf>row = cell</code></pre>").contents == .init(clauses: []))
            #expect(Standard.Living("<h2>?</h2>It asks.").contents.clauses.map(\.id) == [.section("blank-heading")])
        }

        @Test func `a chapter stands for each clause in it that nothing else names, and the innermost counts`() {
            let verdict = Self.verdict(
                [.section("is-a-row-long"), .rule("row")],
                [Self.leaving("rows", "streams"), Self.leaving("rows-3", for: "not done yet", detail: "owner/Issues#7")]
            )
            #expect(verdict == .init(clauses: 6, shown: 2, omitted: [.purpose: 3, .later: 1], findings: []))
            #expect(verdict.leftOut == 3)
        }

        @Test func `a rule in two chapters is left out only when both are`() throws {
            let shown: [Standard.Clause.ID] = [.section("is-a-row-long"), .section("rows-3")]
            let verdict = Self.verdict(shown, [Self.leaving("rows")])
            #expect(verdict.findings.map(\.description) == ["section text/row (text/row): neither shown nor left out", "rule cell (cell = < any text >): neither shown nor left out"])
        }

        @Test func `a chapter that is none, leaves nothing out, or has no reason is a finding`() {
            let verdict = Self.verdict(
                [.section("is-a-row-long"), .section("gone")],
                [Self.leaving("rows", "is-a-row-long", "gone"), Self.leaving("streams", for: "no wish")]
            )
            #expect(
                verdict.findings.map(\.description) == [
                    "section gone: the document has no such clause",
                    "chapter gone: the document has no such chapter",
                    "chapter streams: \"no wish\" is no reason; the reasons are \"obsolete\", \"another package\", \"advice\", \"not done yet\", \"on purpose\"",
                    "chapter is-a-row-long: nothing in it is left out, because each clause of it is stated by itself or by a chapter within it",
                ]
            )
        }

        @Test func `chapters that leave nothing out are found in the order of their names`() {
            let shown: [Standard.Clause.ID] = [
                .section("is-a-row-long"), .section("the-row\u{AD}set-interface"), .section("text/row"), .section("rows-3"), .rule("row"), .rule("cell"),
            ]
            let verdict = Self.verdict(shown, [Self.leaving("streams", "rows")])
            #expect(verdict.findings == [.idle(.chapter("rows")), .idle(.chapter("streams"))])
        }

        @Test func `one clause cannot be left out on purpose`() {
            let verdict = Self.verdict(
                [.section("is-a-row-long")],
                [Self.leaving("rows", "streams"), .init(clauses: [.section("rows-3")], reason: "on purpose", detail: "Too hard.")]
            )
            #expect(verdict.findings == [.unreasoned(.section("rows-3"), reason: "on purpose")])
            #expect(verdict.findings.first?.description.hasSuffix("the reasons are \"obsolete\", \"another package\", \"advice\", \"not done yet\"") == true)
        }
    }
#endif
