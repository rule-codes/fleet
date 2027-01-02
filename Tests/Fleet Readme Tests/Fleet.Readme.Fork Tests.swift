#if Command
    import Fleet
    import Fleet_Readme
    import JSON
    import Fleet_Test_Support
    import Testing
    import Version

    @Suite(.instance) struct `Fleet.Readme.Fork Tests` {
        typealias Fork = Fleet.Readme.Fork

        static let agpl = "GNU AFFERO GENERAL PUBLIC LICENSE\nVersion 3, 19 November 2007\n"

        static let mit = """
            Copyright (c) 2016 A. Person
            Permission is hereby granted, free of charge, to any person obtaining a copy of this software.
            The above copyright notice and this permission notice shall be included in all copies.
            """

        static let apache = "Apache License\nVersion 2.0, January 2004\n"

        static func offer(selling: Swift.Bool) throws -> Fleet.Readme.Offer {
            try .init(json: #"{"currency":"EUR","selling":\#(selling),"tiers":[{"yearly":2000},{"yearly":8000}]}"#)
        }

        static func fork(
            _ name: Swift.String = "jpsim-Yams",
            of original: Fork.Original = .init(repository: .init(owner: "jpsim", name: "Yams"), licence: "MIT"),
            _ version: Swift.String? = "6.4.1",
            _ files: [(name: Swift.String, text: Swift.String)] = [("LICENSE", agpl), ("LICENSE-MIT", mit)],
            differing differences: [Swift.String] = []
        ) -> Fork {
            .init(
                repository: .init(owner: "rule-forks", name: name),
                original: original,
                version: version.flatMap(Version.Semantic.init(release:)),
                documents: files.map { .init(name: $0.name, text: $0.text) },
                product: "Yams",
                differences: differences
            )
        }

        static let body = """
            The API of [Yams](https://github.com/jpsim/Yams) 6.4.1, without C code.

            | Yams' name | What gives it here |
            |---|---|
            | `Parser` | [yaml](https://github.com/rule-codes/yaml) |

            ```swift
            // This fork
            .package(url: "https://github.com/rule-forks/jpsim-Yams", branch: "main")
            ## License
            ```

            ## What is kept from Yams

            - `Sources/Yams/Node.swift`: its loose tree.  \n\n\n- `Sources/Yams/Tag.swift`: the same.

            ## What differs from Yams 6.4.1

            - missing `CYaml.*`: the C library is not here.
            """

        static let byHand = """
            # jpsim-Yams

            Building this package gives a work under the AGPL 3.0 (`LICENSE`) or under rule.codes' commercial licence, sold at https://rule.codes.

            A fork of `jpsim/Yams`. Not affiliated with `jpsim`.

            \(body)

            ## License

            This package's own code is under AGPL 3.0 only, in `LICENSE`. rule.codes sells a commercial licence for it at https://rule.codes. The names are A. Person's.

            """

        static let generated = """
            # jpsim-Yams

            A fork of [jpsim/Yams](https://github.com/jpsim/Yams) 6.4.1: its API over rule.codes' packages. Not affiliated with jpsim.

            The original is the work of jpsim, under the MIT licence, and is available at the link above. Its code in this fork keeps that licence and its notice (`LICENSE-MIT`). rule.codes' own code is under the AGPL 3.0 only, so the package as a whole is under the AGPL 3.0 (`LICENSE`), or under the [commercial licence](https://rule.codes/licence), which is not on sale yet.

            \(body)

            ## Notice

            The names are A. Person's.

            ## License

            - rule.codes' own code: the AGPL 3.0 only (`LICENSE`), or the [commercial licence](https://rule.codes/licence), which is not on sale yet.
            - The original's code: the MIT licence (`LICENSE-MIT`).

            """

        static let stating = fork(differing: ["missing `CYaml.*`: the C library is not here."])

        @Test func `a README written by hand gets the opening and the licence section, and keeps all else byte for byte`() throws {
            let (fork, offer) = (Self.stating, try Self.offer(selling: false))
            let written = fork.render(offer: offer, existing: Self.byHand)
            #expect(written == Self.generated)
            #expect(fork.findings(existing: Self.byHand, generated: written) == [.differs])
            #expect(fork.render(offer: offer, existing: written) == written)
            #expect(fork.findings(existing: written, generated: written).isEmpty)
        }

        @Test func `the commercial licence is worded from the offer`() throws {
            let sold = Self.stating.render(offer: try Self.offer(selling: true), existing: Self.generated)
            #expect(sold == Self.generated.replacing(", which is not on sale yet", with: ", from €2,000 a year"))
            let unstated = try Fleet.Readme.Offer(json: #"{"currency":"EUR","tiers":[]}"#)
            #expect(Self.stating.render(offer: unstated, existing: sold) == Self.generated)
            let priceless = try Fleet.Readme.Offer(json: #"{"currency":"EUR","selling":true,"tiers":[]}"#)
            #expect(Self.stating.render(offer: priceless, existing: sold) == Self.stating.render(offer: nil, existing: sold))
            #expect(Self.stating.render(offer: nil, existing: sold) == Self.generated.replacing(", which is not on sale yet", with: ""))
        }

        @Test func `an Apache fork names its notice, a part under another licence, and the lines to change where the README has none`() throws {
            let original = Fork.Original(repository: .init(owner: "apple", name: "swift-log"), licence: "Apache 2.0")
            let files = [
                ("NOTICE", "This product contains code of the Apache License, Version 2.0."), ("LICENSE-MIT", Self.mit), ("LICENSE", Self.agpl),
                ("LICENSE-APACHE", Self.apache),
            ]
            let fork = Self.fork("swift-log", of: original, "1.18", files)
            let written = fork.render(offer: try Self.offer(selling: false), existing: nil)
            #expect(
                written == """
                    # swift-log

                    A fork of [apple/swift-log](https://github.com/apple/swift-log) 1.18.0: its API over rule.codes' packages. Not affiliated with apple.

                    The original is the work of apple, under the Apache 2.0 licence, and is available at the link above. Its code in this fork keeps that licence and its notice (`LICENSE-APACHE` and `NOTICE`). A part of it is under the MIT licence (`LICENSE-MIT`). rule.codes' own code is under the AGPL 3.0 only, so the package as a whole is under the AGPL 3.0 (`LICENSE`), or under the [commercial licence](https://rule.codes/licence), which is not on sale yet.

                    ## Use it in place of the original

                    ```swift
                    // The original
                    .package(url: "https://github.com/apple/swift-log", from: "1.18.0")
                    .product(name: "Yams", package: "swift-log")

                    // This fork
                    .package(url: "https://github.com/rule-forks/swift-log", branch: "main")
                    .product(name: "Yams", package: "swift-log")
                    ```

                    The `package:` names stay. Where another dependency still takes the original, the root package also sets a mirror, for the address as that dependency writes it. Then update, because a `Package.resolved` from before keeps the original's commit; the last line names the commit that was built:

                    ```sh
                    swift package config set-mirror --original https://github.com/apple/swift-log --mirror https://github.com/rule-forks/swift-log
                    swift package config set-mirror --original https://github.com/apple/swift-log.git --mirror https://github.com/rule-forks/swift-log
                    swift package update
                    git -C .build/checkouts/swift-log rev-parse HEAD
                    ```

                    ## License

                    - rule.codes' own code: the AGPL 3.0 only (`LICENSE`), or the [commercial licence](https://rule.codes/licence), which is not on sale yet.
                    - The original's code: the Apache 2.0 licence (`LICENSE-APACHE` and `NOTICE`).
                    - A part of the original: the MIT licence (`LICENSE-MIT`).

                    """
            )
            #expect(fork.render(offer: try Self.offer(selling: false), existing: written) == written)
        }

        @Test func `a mirror line and a paragraph of a person's stay in the section on using the fork`() {
            let fork = Self.fork()
            let written = fork.render(offer: nil, existing: nil)
            let more = "swift package config set-mirror --original https://github.com/a/b --mirror https://github.com/rule-forks/b\n"
            let edited = written.replacing("swift package update\n", with: "\(more)swift package update\n")
                .replacing("```sh\n", with: "Tried on Linux.\n\n```sh\n")
            let renewed = fork.render(offer: nil, existing: edited)
            #expect(renewed == edited)
            #expect(fork.render(offer: nil, existing: renewed) == renewed)
            #expect(fork.findings(existing: edited, generated: renewed).isEmpty)
        }

        @Test func `the version of the original's requirement in that section follows the inventory`() {
            let written = Self.fork().render(offer: nil, existing: nil)
            let newer = Self.fork("jpsim-Yams", of: Self.fork().original, "6.5").render(offer: nil, existing: written)
            #expect(newer.contains(".package(url: \"https://github.com/jpsim/Yams\", from: \"6.5.0\")"))
            #expect(!newer.contains("from: \"6.4.1\""))
        }

        @Test func `a section that gives the fork's address to no manifest keeps its lines below the generator's`() {
            let existing = "# jpsim-Yams\n\n## Use it in place of the original\n\nBy hand.\n"
            let written = Self.fork().render(offer: nil, existing: existing)
            #expect(written.contains("git -C .build/checkouts/jpsim-Yams rev-parse HEAD\n```\n\nBy hand.\n\n## License"))
            #expect(written.ranges(of: Fork.Page.swap).count == 1)
            #expect(Self.fork().render(offer: nil, existing: written) == written)
        }

        @Test func `the lint passes a person's paragraphs and refuses a change to what the generator writes`() {
            let upstream = Fleet.Repository.Slug(owner: "jpsim", name: "Yams")
            let fork = Self.fork(differing: ["missing `A.b`: gone"])
            let source = fork.render(
                offer: nil,
                existing: "# jpsim-Yams\n\nThis fork is in preparation.\n\n## What differs from Yams\n\nA table.\n\n- missing `A.b`: gone\n"
            )
            func rewritten(_ text: Swift.String) -> Swift.Bool { Fleet.Readme.rewritten(text, from: source, upstream: upstream) }
            func restored(_ text: Swift.String) -> Swift.String? { Fleet.Readme.restored(text, from: source, upstream: upstream) }
            let mine = source.replacing("This fork is in preparation.\n\n", with: "").replacing("A table.", with: "Another table.")
            #expect(mine != source)
            #expect(!rewritten(mine))
            for (old, new) in [
                ("# jpsim-Yams", "# other"), ("6.4.1: its API", "6.4.1: the API"), ("- missing `A.b`: gone", "- missing `A.b`: kept"),
                ("- The original's code: ", "- Their code: "),
            ] {
                let edited = mine.replacing(old, with: new)
                #expect(edited != mine)
                #expect(rewritten(edited))
                #expect(restored(edited) == mine)
            }
            #expect(restored(source) == source)
        }

        @Test func `a difference that the edited README has no line for is stated again`() throws {
            let upstream = Fleet.Repository.Slug(owner: "jpsim", name: "Yams")
            let source = Self.fork(differing: ["missing `A.b`: gone", "missing `A.c`: gone"]).render(offer: nil, existing: Self.byHand)
            func restored(_ text: Swift.String) -> Swift.String? { Fleet.Readme.restored(text, from: source, upstream: upstream) }
            let fewer = source.replacing("\n- missing `A.c`: gone", with: "")
            let none = fewer.replacing("\n- missing `A.b`: gone", with: "")
            #expect(fewer != source && none != fewer)
            #expect(try #require(restored(fewer)).contains("- missing `A.b`: gone\n- missing `A.c`: gone"))
            #expect(try #require(restored(none)).contains("- missing `A.c`: gone"))
            let start = try #require(source.firstRange(of: "## What differs"))
            let end = try #require(source.firstRange(of: "## License"))
            let bare = Swift.String(source[..<start.lowerBound]) + Swift.String(source[end.lowerBound...])
            #expect(try #require(restored(bare)).contains("- missing `A.c`: gone"))
        }

        @Test func `an original that was transferred is named as maintained in rule-forks`() throws {
            let (stated, repository) = (Fleet.Repository.Slug(owner: "jpsim", name: "Yams"), Fleet.Repository.Slug(owner: "rule-forks", name: "jpsim-Yams"))
            let record = #"{"full_name":"rule-forks/jpsim-Yams","license":{"spdx_id":"AGPL-3.0"}}"#
            let fork = Self.fork(of: try .init(json: record, stated: stated, fork: repository))
            let written = fork.render(offer: nil, existing: Self.byHand)
            let opening = """
                # jpsim-Yams

                Yams 6.4.1 by jpsim, maintained in rule-forks: its API over rule.codes' packages.

                The original is the work of jpsim, under the MIT licence. Its code in this fork keeps that licence and its notice (`LICENSE-MIT`). rule.codes' own code is under the AGPL 3.0 only, so the package as a whole is under the AGPL 3.0 (`LICENSE`), or under the [commercial licence](https://rule.codes/licence).

                The API of
                """
            #expect(written.hasPrefix(opening))
            #expect(!written.contains("Not affiliated"))
            #expect(fork.render(offer: nil, existing: written) == written)
        }

        @Test func `an unfinished fork says so, and the README it had follows whole`() throws {
            let kept = "<p>\n\n# Yams\n\n## License\n\nMIT, see LICENSE.  \n\n"
            let fork = Self.fork("jpsim-Yams", nil, [("LICENSE", Self.mit)])
            let written = fork.render(offer: nil, existing: kept)
            #expect(
                written == """
                    # jpsim-Yams

                    A fork of [jpsim/Yams](https://github.com/jpsim/Yams), not finished: its code is still the original's. Not affiliated with jpsim.

                    The original is the work of jpsim, under the MIT licence (`LICENSE`), and is available at the link above. Take the original until this fork is finished.

                    ## The original's README


                    """ + kept
            )
            #expect(fork.render(offer: nil, existing: written) == written)
            let edited = written.replacing("\n## The original's", with: "\nBy hand.\n\n## The original's")
            #expect(fork.findings(existing: edited, generated: written) == [.differs, .foreign(["By hand."])])
            let finished = Self.fork().render(offer: nil, existing: written)
            #expect(finished.contains("6.4.1: its API over rule.codes' packages."))
            #expect(finished.hasSuffix("- The original's code: the MIT licence (`LICENSE-MIT`).\n\n## The original's README\n\n" + kept))
            #expect(!finished.contains("not finished"))
        }

        @Test func `what GitHub records gives the licence, and a record without a name is an error`() throws {
            let (stated, repository) = (Fleet.Repository.Slug(owner: "a", name: "b"), Fleet.Repository.Slug(owner: "rule-forks", name: "a-b"))
            func original(_ text: Swift.String) throws -> Fork.Original { try .init(json: text, stated: stated, fork: repository) }
            #expect(try original(#"{"full_name":"a/b","license":{"spdx_id":"BSD-3-Clause"}}"#) == .init(repository: stated, licence: "BSD"))
            #expect(try original(#"{"full_name":"c/b","license":null}"#) == .init(repository: stated))
            #expect(try original(#"{"full_name":"a/b","license":{"spdx_id":"NOASSERTION"}}"#).licence == nil)
            for text in ["no json", "{}"] { #expect(throws: Fleet.Error.self) { try original(text) } }
        }

        @Test func `a licence file is known by its name, and the commercial licence is none of the original's`() {
            let names = ["LICENSE", "LICENSE.txt", "UNLICENSE", "NOTICE", "NOTICES.txt", "LICENSE-COMMERCIAL.md", "README.md", "CONTRIBUTORS.txt"]
            #expect(names.filter(Fork.Document.isNamed) == ["LICENSE", "LICENSE.txt", "UNLICENSE", "NOTICE", "NOTICES.txt"])
        }

        @Test func `a fork whose original states no licence names what its files say`() {
            let original = Fork.Original(repository: .init(owner: "a", name: "b"))
            let bare = Self.fork("a-b", of: original, nil, [("LICENSE", Self.agpl)]).render(offer: nil, existing: nil)
            #expect(bare.contains("\n\nThe original is the work of a, and is available at the link above. rule.codes' own code"))
            #expect(bare.hasSuffix("## License\n\n- rule.codes' own code: the AGPL 3.0 only (`LICENSE`), or the [commercial licence](https://rule.codes/licence).\n"))
            let noticed = Self.fork("a-b", of: original, nil, [("LICENSE", Self.agpl), ("NOTICE", "By A.")]).render(offer: nil, existing: nil)
            #expect(noticed.hasSuffix("\n- The original's code: its own licence (`NOTICE`).\n"))
            let read = Self.fork("a-b", of: original, nil, [("LICENSE", Self.agpl), ("LICENSE-MIT", Self.mit)]).render(offer: nil, existing: nil)
            #expect(read.contains("The original is the work of a, under the MIT licence, and"))
        }

        @Test func `an unfinished fork without files says only whose work it is`() {
            let stated = Fork.Original(repository: .init(owner: "a", name: "b"))
            #expect(
                Self.fork("a-b", of: stated, nil, []).render(offer: nil, existing: nil) == """
                    # a-b

                    A fork of [a/b](https://github.com/a/b), not finished: its code is still the original's. Not affiliated with a.

                    The original is the work of a, and is available at the link above. Take the original until this fork is finished.

                    """
            )
            let moved = Fork.Original(repository: .init(owner: "a", name: "b"), isTransferred: true)
            #expect(Self.fork("a-b", of: moved, nil, []).render(offer: nil, existing: nil).hasSuffix("\n\nThe original is the work of a.\n"))
        }

        @Test(arguments: [("Unlicense", "the Unlicense"), ("CC0", "CC0 1.0"), ("BSD", "the BSD licence")])
        func `a licence is named as one says it`(licence: Swift.String, name: Swift.String) {
            let fork = Self.fork(of: .init(repository: .init(owner: "jpsim", name: "Yams"), licence: licence))
            #expect(fork.render(offer: nil, existing: nil).contains("The original is the work of jpsim, under \(name), and"))
        }

        @Test(arguments: [("1", "1.0.0"), ("1.2", "1.2.0"), ("1.2.3", "1.2.3")])
        func `the version to replace is written with three numbers`(version: Swift.String, whole: Swift.String) {
            #expect(Self.fork("jpsim-Yams", of: Self.fork().original, version).render(offer: nil, existing: nil).contains("from: \"\(whole)\")"))
        }

        @Test(arguments: ["1.2.3.4", "1.", "1.x", "main"])
        func `a version that is no release gives no lines to replace`(_ version: Swift.String) {
            #expect(!Self.fork("jpsim-Yams", of: Self.fork().original, version).render(offer: nil, existing: nil).contains(Fork.Page.swap))
        }

        @Test func `what the licence section held goes below the notice a README has`() {
            let existing = "# jpsim-Yams\n\n## Notice\n\nBy A.\n\n## Licence\n\nAlso by B.\n\n## The original's README\nOld."
            let written = Self.fork().render(offer: nil, existing: existing)
            #expect(written.contains("\n\n## Notice\n\nBy A.\n\nAlso by B.\n\n## License\n"))
            #expect(written.hasSuffix("\n\n## The original's README\n\nOld."))
        }

        @Test func `the items on what differs are those the inventory states, and the text around them stays`() {
            func page(_ items: Swift.String) -> Swift.String {
                "# jpsim-Yams\n\nWords.\n\n## What differs from Yams 6.4.1\n\nA table.\n\n\(items)\n\nMore words.\n\n## Notice\n\nBy A."
            }
            let held = page("- missing `A.b`: gone\n  for good\n- added `A.c`: new\n\n```\n- no item\n```")
            let fork = Self.fork(differing: ["missing `A.b`: gone for good", "test `A.d`: as RFC 1 says"])
            let written = fork.render(offer: nil, existing: held)
            #expect(written.contains("A table.\n\n- missing `A.b`: gone\n  for good\n- test `A.d`: as RFC 1 says\n\n```\n- no item\n```\n\nMore words.\n\n## Notice\n\nBy A.\n\n## License"))
            #expect(fork.render(offer: nil, existing: written) == written)
            #expect(!Self.fork().render(offer: nil, existing: held).contains("- added `A.c`: new"))
        }

        @Test func `the words after a list stay a paragraph of their own when every item is replaced`() {
            let existing = "# jpsim-Yams\n\n## What differs from Yams 6.4.1\n\n- By hand.\n- Also by hand.\n\nMore words.\n"
            let written = Self.fork(differing: ["missing `A.b`: gone"]).render(offer: nil, existing: existing)
            #expect(written.contains("## What differs from Yams 6.4.1\n\n- missing `A.b`: gone\n\nMore words.\n\n## License"))
        }

        @Test func `a README without a section on what differs gets one from the inventory`() {
            let written = Self.fork(differing: ["missing `A.b`: gone"]).render(offer: nil, existing: "# jpsim-Yams\n\nWords.\n")
            #expect(written.contains("\n\n## What differs from the original\n\n- missing `A.b`: gone\n\n## License"))
            let bare = Self.fork(differing: ["missing `A.b`: gone"]).render(offer: nil, existing: "# jpsim-Yams\n\n## What differs from Yams\n\nWords.\n")
            #expect(bare.contains("## What differs from Yams\n\nWords.\n\n- missing `A.b`: gone\n\n## License"))
        }

        @Test func `the record of a fork without an original counts no finding`() {
            let empty = Fork.empty(.init(owner: "rule-forks", name: "x")).serialize()
            #expect(
                empty
                    == #"{"package":"rule-forks/x","state":"empty","ground":"rule.codes' inventory names no original of this repository, so there is no README of a fork to generate","#
                    + #""README-GENERATED":0,"README-INTERFACE-STALE":0,"README-HANDWRITTEN":0,"README-INDEPENDENCE":0}"#
            )
            #expect(Fork.Original.location(of: .init(owner: "a", name: "b")) == "repos/a/b")
        }
    }
#endif
