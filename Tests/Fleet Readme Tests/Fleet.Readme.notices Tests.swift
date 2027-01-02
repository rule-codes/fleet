#if Command
    import Fleet
    import Fleet_Laws
    import Fleet_Readme
    import Fleet_Standard
    import Fleet_Test_Support
    import Testing

    @Suite(.instance)
    struct `Fleet.Readme.notices Tests` {
        static let old = "# clock\n\n## Left out\n\n- A part, by hand.\n\n## Notice\n\nBy hand.\n"

        static let excludes: [Fleet.Inventory.Row.Exclusion] = [
            .init(what: ["leap seconds"], reason: "on purpose", detail: "a clock has none."),
            .init(what: ["time zones"], reason: "another package", detail: "owner/zone"),
        ]

        static let stated = """
            ## Left out

            - Leap seconds: a clock has none.
            - Time zones: in another package: owner/zone
            """

        static let pointer = """
            ## Notice

            The notices of third-party material are in [NOTICE.md](NOTICE.md).
            """

        static func rendered(standard: Fleet.Standard?, noticed: Bool, existing: String?, earlier: String? = nil) -> String {
            Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "clock"),
                row: nil,
                manifest: .init(),
                interface: nil,
                laws: .init(),
                standard: standard,
                existing: existing,
                earlier: earlier,
                noticed: noticed
            )
        }

        @Test
        func `NOTICE_md is the source of the Notice section, over what README_md held`() {
            let readme = Self.rendered(standard: nil, noticed: true, existing: Self.old)

            #expect(Fleet.Readme.Kept.notice.section(in: readme) == Self.pointer)
            #expect(Fleet.Readme.Kept.leftOut.section(in: readme) == "## Left out\n\n- A part, by hand.")
            #expect(Self.rendered(standard: nil, noticed: true, existing: readme) == readme)
            #expect(Fleet.Readme.handwritten(in: readme).isEmpty)
        }

        @Test
        func `what the inventory states is the source of the Left out section of a package`() {
            let standard = Fleet.Readme.omitting(excludes: Self.excludes, of: .init(owner: "rule-codes", name: "clock"))
            let readme = Self.rendered(standard: standard, noticed: false, existing: Self.old)

            #expect(Fleet.Readme.Kept.leftOut.section(in: readme) == Self.stated)
            #expect(Fleet.Readme.Kept.notice.section(in: readme) == "## Notice\n\nBy hand.")
        }

        @Test
        func `a package with neither source and no old section has neither section`() {
            let standard = Fleet.Readme.omitting(excludes: [], of: .init(owner: "rule-codes", name: "clock"))
            let readme = Self.rendered(standard: standard, noticed: false, existing: nil)

            #expect(standard == nil)
            #expect(!readme.contains("## Left out"))
            #expect(!readme.contains("## Notice"))
        }

        @Test
        func `a package with neither source keeps both old sections, and gets back one it lost`() {
            let kept = Self.rendered(standard: nil, noticed: false, existing: Self.old)
            let restored = Self.rendered(standard: nil, noticed: false, existing: "# clock\n", earlier: Self.old)

            #expect(kept.hasSuffix("\n\n## Left out\n\n- A part, by hand.\n\n## Notice\n\nBy hand.\n"))
            #expect(restored == kept)
        }

        @Test
        func `an earlier commit is asked only for a section that has no source and that README_md lacks`() {
            let standard = Fleet.Readme.omitting(excludes: Self.excludes, of: .init(owner: "rule-codes", name: "clock"))

            #expect(Fleet.Readme.lacking(in: nil, standard: nil, noticed: false) == [.start, .leftOut, .notice])
            #expect(Fleet.Readme.lacking(in: nil, standard: standard, noticed: true) == [.start])
            #expect(Fleet.Readme.lacking(in: Self.old, standard: nil, noticed: false) == [.start])
        }

        @Test
        func `a clause cannot be left out on purpose`() {
            let standard = Fleet.Standard(document: .rfc("1"), omissions: [.init(clauses: [.section("1")], reason: "on purpose", detail: "Too hard.")])
            let readme = Self.rendered(standard: standard, noticed: false, existing: nil)

            #expect(readme.contains("\n- Section 1: on purpose\n"))
        }

        @Test
        func `a chapter and a section of a living standard are named by their anchors`() {
            let standard = Fleet.Standard(
                document: .html,
                omissions: [
                    .init(clauses: [.chapter("workers"), .chapter("worklets")], reason: "on purpose", detail: "They run scripts."),
                    .init(clauses: [.section("is-this-html5?"), .section("A.1")], reason: "advice", detail: "It asks nothing."),
                ]
            )
            let readme = Self.rendered(standard: standard, noticed: false, existing: nil)

            #expect(readme.contains("\n- The chapters `workers` and `worklets`: They run scripts.\n"))
            #expect(readme.contains("\n- Section `is-this-html5?` and appendix A.1: advice that code cannot carry out. It asks nothing.\n"))
        }
    }
#endif
