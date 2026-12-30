#if Command
    import Fleet
    import Fleet_Source
    import Testing

    @Suite struct `Fleet.Source.Surface.Kept Tests` {
        @Test func `a kept part is read under its heading only, and never in a code block`() {
            let readme = """
                - `Sources/Before`: no kept part.
                ## What is kept from Box 1.0.0
                ```
                - `Sources/Code`: an example.
                ## Usage
                ```
                * `Sources/Star//`:   two reasons.
                - Sources/Plain: no code.
                - `/`: nothing.
                - `Sources/Late` : no reason follows the name.
                # Box
                - `Sources/After`: no kept part.
                """
            #expect(Fleet.Source.Surface.Kept(readme: readme).parts == ["Sources/Star": "two reasons."])
        }

        @Test func `a kept file is one that is the same as the upstream's`() {
            let upstream = [
                (path: "Sources/Kept/A.swift", text: "a"), (path: "Sources/Kept/B.swift", text: "b"), (path: "Sources/Kept/C.swift", text: "c"),
                (path: "Sources/Own.swift", text: "d"), (path: "", text: "e"),
            ]
            let texts = ["Sources/Kept/A.swift": "a", "Sources/Kept/B.swift": "changed", "Sources/Own.swift": "d", "": "e"]
            let kept = Fleet.Source.Surface.Kept(parts: ["Sources/Kept": "a reason"])
            #expect(kept.files(of: upstream) { texts[$0] } == ["Sources/Kept/A.swift"])
            #expect(Fleet.Source.Surface.Kept().files(of: upstream) { texts[$0] }.isEmpty)
        }
    }
#endif
