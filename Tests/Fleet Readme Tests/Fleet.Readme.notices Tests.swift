#if Command
    import Fleet
    import Fleet_Laws
    import Fleet_Readme
    import Fleet_Standard
    import Fleet_Test_Support
    import Testing

    @Suite(.instance)
    struct `Fleet.Readme.notices Tests` {
        static let old = "# clock\n\n## Left out\n\n- A part, by hand.\n\nA paragraph, by hand.\n\n## Notice\n\nBy hand.\n"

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

        static func rendered(standard: Fleet.Standard?, noticed: Bool, existing: String?) -> String {
            Fleet.Readme.render(
                repository: .init(owner: "rule-codes", name: "clock"),
                row: nil,
                manifest: .init(),
                interface: nil,
                laws: .init(),
                standard: standard,
                existing: existing,
                noticed: noticed
            )
        }

        @Test
        func `NOTICE_md is the one source of the Notice section, and what README_md held goes`() {
            let readme = Self.rendered(standard: nil, noticed: true, existing: Self.old)

            #expect(readme.hasSuffix("\n\n" + Self.pointer + "\n"))
            #expect(!readme.contains("by hand"))
            #expect(Self.rendered(standard: nil, noticed: true, existing: readme) == readme)
            #expect(Fleet.Readme.handwritten(in: readme).isEmpty)
        }

        @Test
        func `what the inventory states is the one source of the Left out section of a package`() {
            let standard = Fleet.Readme.omitting(excludes: Self.excludes, of: .init(owner: "rule-codes", name: "clock"))
            let readme = Self.rendered(standard: standard, noticed: false, existing: Self.old)

            #expect(readme.hasSuffix("\n\n" + Self.stated + "\n"))
            #expect(!readme.contains("by hand"))
            #expect(!readme.contains("## Notice"))
        }

        @Test
        func `a package with neither source has neither section, whatever README_md holds, and the sweep may write it`() {
            let standard = Fleet.Readme.omitting(excludes: [], of: .init(owner: "rule-codes", name: "clock"))
            let readme = Self.rendered(standard: standard, noticed: false, existing: Self.old)

            #expect(standard == nil)
            #expect(!readme.contains("## Left out"))
            #expect(!readme.contains("## Notice"))
            #expect(Fleet.Readme.handwritten(in: Self.old).isEmpty)
            #expect(Fleet.Readme.findings(existing: Self.old, generated: readme) == [.differs])
        }

        @Test
        func `an opening line above the old sections alone stays a person's text`() {
            #expect(Fleet.Readme.handwritten(in: "# clock\n\nBy hand.\n\n## Notice\n\nText.\n") == ["By hand."])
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
