#if Command
    import Git
    import JSON
    import Path
    import Fleet
    import Testing

    @testable import Fleet_Fork

    @Suite struct `Fleet.Fork.Accepted Tests` {
        typealias Accepted = Fleet.Fork.Accepted
        typealias Difference = Fleet.Fork.Difference
        typealias Oracle = Fleet.Fork.Oracle
        typealias Surface = Fleet.Fork.Surface

        static let readme = """
            # fixture-fork

            - missing `Outside.list`: an item above the heading is no difference.

            ## What differs from the upstream's package

            - missing `Box.value`: Swift does not take this
              on a static property.
            - test `ATests.testOld`: it tests internals.
            - target `MacroTests`: it needs forks that do not exist yet.
            - different `Box.count`: the fork has since closed this gap.
            - The floor is that of rule.codes.

            A paragraph of prose.

            ```swift
            - missing `Inside.fence`
            ```

            ## License

            - missing `License.text`
            """

        static let accepted = Accepted(readme: Self.readme)

        @Test func `a heading ends an item, and one below the second level leaves the list open`() {
            let read = Accepted(readme: "## What differs from it\n- missing `A`: x\n### More\nprose\n- missing `B`: y\n## End\n- missing `C`: z")
            #expect(read.differences.map(\.text) == ["- missing `A`: x", "prose", "- missing `B`: y"])
            #expect(read.unchecked.first?.message == "README line 4: not checked: prose")
        }

        @Test(
            arguments: [
                (": 3 against 2: a copy", 3), (" on Linux: 12 against 0: a copy", 12), ("", nil), (" 3 against 2: a copy", nil), (": many against 2: a copy", nil),
                (": 3 of 2: a copy", nil), (": 3 against few: a copy", nil), (": 3 against 2", nil), (": 3 against 2:  ", nil),
            ] as [(Swift.String, Swift.Int?)]
        )
        func `an allocates item states what is held, against what and why`(rest: Swift.String, held: Swift.Int?) {
            let item = Difference(item: "- allocates `Box.f()`\(rest)", line: 3)
            #expect(item.held == held)
            #expect(item.fault == (held == nil ? .counts : nil))
            #expect(item.message.contains("an allocates item is written ``- allocates `Module.name`: <held> against <original>: <cause>``") == (held == nil))
        }

        @Test func `the platform of a sweep is read from its name, each kind of Linux as Linux`() {
            typealias Platform = Difference.Platform
            #expect(["linux", "linux-release", "macos", "windows", "embedded"].map { Platform(sweep: $0) } == [.linux, .linux, .macOS, .windows, nil])
        }

        @Test func `an item under the heading that starts with a gap kind and a code span is checked, and any other is not checked`() {
            #expect(
                Self.accepted.differences == [
                    Difference(
                        kind: .missing,
                        subject: "Box.value",
                        line: 7,
                        text: "- missing `Box.value`: Swift does not take this on a static property."
                    ),
                    Difference(kind: .test, subject: "ATests.testOld", line: 9, text: "- test `ATests.testOld`: it tests internals."),
                    Difference(
                        kind: .target,
                        subject: "MacroTests",
                        line: 10,
                        text: "- target `MacroTests`: it needs forks that do not exist yet."
                    ),
                    Difference(
                        kind: .different,
                        subject: "Box.count",
                        line: 11,
                        text: "- different `Box.count`: the fork has since closed this gap."
                    ),
                    Difference(kind: nil, line: 12, text: "- The floor is that of rule.codes."),
                    Difference(kind: nil, line: 14, text: "A paragraph of prose."),
                    Difference(kind: nil, line: 16, text: "```swift - missing `Inside.fence` ```"),
                ]
            )
            #expect(Self.accepted.unchecked.map(\.line) == [12, 14, 16])
        }

        @Test func `an item that states a speed or a behaviour is known, takes no gap and is no finding`() {
            let accepted = Accepted(readme: "## What differs from it\n\n- slower `Box.value`: 4.7 times.\n- behaviour `Box`: it ends later.\n")
            #expect(accepted.differences.map(\.kind) == [.slower, .behaviour])
            #expect(accepted.unchecked.isEmpty && accepted.faulty.isEmpty)
            let gap = Surface.Gap(kind: .missing, module: "Box", symbol: "Box.value", message: "")
            let review = accepted.review([gap])
            #expect(review.unlisted == [gap])
            #expect(review.stale.isEmpty)
        }

        @Test func `an item with an unknown kind or platform accepts nothing, and its line and word are named`() {
            let accepted = Accepted(
                readme: """
                    ## What differs from it

                    - mising `Box.value`: a typing error.
                    - different `Box.count` on LINUX: letters of any case.
                    - different `Box.size` on Plan9: no such platform.
                    - The `Box.other` moved.
                    - fallback `Box.engine`: an input, rule-codes/box#1.
                    """
            )
            #expect(accepted.faulty.map(\.line) == [3, 5])
            #expect(accepted.faulty.map(\.fault) == [.kind("mising"), .platform("Plan9")])
            #expect(accepted.faulty.first?.message.contains("README line 3: `mising` is no kind") == true)
            #expect(accepted.faulty.last?.message.contains("README line 5: `Plan9` is no platform") == true)
            #expect(accepted.faulty.last?.message.contains("the platforms are `Linux`, `macOS`, `Windows`") == true)
            #expect(accepted.unchecked.map(\.line) == [6])
            #expect(accepted.differences.map(\.platform) == [nil, .linux, nil, nil, nil])
            #expect(accepted.fallbacks.count == 1)
            let gaps = ["Box.value", "Box.size"].map { Surface.Gap(kind: .different, module: "Box", symbol: $0, message: "") }
            #expect(accepted.review(gaps, on: .linux).accepted.isEmpty)
        }

        @Test func `a README without the heading lists no difference`() {
            #expect(Accepted(readme: "# fork\n\n- missing `Box.value`\n").differences.isEmpty)
        }

        @Test func `a surface gap the README lists gives no finding, one it does not list gives one, and a listed difference without a gap gives one`() {
            let listed = Surface.Gap(kind: .missing, module: "Box", symbol: "Box.value", message: "the fork declares no property Box.value")
            let unlisted = Surface.Gap(kind: .missing, module: "Box", symbol: "Box.other", message: "the fork declares no property Box.other")
            let review = Self.accepted.review([listed, unlisted])
            #expect(review.accepted == [listed])
            #expect(review.unlisted == [unlisted])
            #expect(review.stale.map(\.subject) == ["Box.count"])
        }

        @Test func `an item that names a platform lists its gap there and is no finding elsewhere`() {
            let accepted = Accepted(readme: "## What differs from it\n\n- different `Box.value` on Linux: it exists there alone.\n")
            #expect(accepted.differences.map(\.platform) == [.linux])
            let gap = Surface.Gap(kind: .different, module: "Box", symbol: "Box.value", message: "")
            #expect(accepted.review([gap], on: .linux).accepted == [gap])
            #expect(accepted.review([Surface.Gap](), on: .linux).stale.map(\.subject) == ["Box.value"])
            #expect(accepted.review([Surface.Gap](), on: .macOS).stale.isEmpty)
            #expect(accepted.review([gap], on: .macOS).unlisted == [gap])
        }

        @Test func `an oracle item is judged on the platform it names, and one without a platform on every platform`() {
            let accepted = Accepted(readme: "## What differs from it\n\n- test `ATests.testLinux` on Linux\n- test `ATests.testBoth`\n")
            let there = Oracle.Gap(kind: .test, symbol: "ATests.testLinux", message: "")
            let everywhere = Oracle.Gap(kind: .test, symbol: "ATests.testBoth", message: "")
            #expect(accepted.review([there, everywhere], on: .linux).accepted == [there, everywhere])
            #expect(accepted.review([Oracle.Gap](), on: .linux).stale.map(\.subject) == ["ATests.testLinux", "ATests.testBoth"])
            #expect(accepted.review([Oracle.Gap](), on: .macOS).stale.map(\.subject) == ["ATests.testBoth"])
            #expect(accepted.review([there, everywhere], on: .macOS).unlisted == [there])
            #expect(
                accepted.review([Oracle.Gap](), on: .linux).stale.first?.message
                    == "README line 3: the README lists test `ATests.testLinux` on Linux, and the tool finds no such gap"
            )
        }

        @Test func `a surface gap is listed by its symbol with or without its module, and only by its own kind`() {
            let accepted = Accepted(readme: "## What differs from it\n\n- missing `Box.Box.value`\n- added `Box.value`\n")
            let gap = Surface.Gap(kind: .missing, module: "Box", symbol: "Box.value", message: "")
            let review = accepted.review([gap])
            #expect(review.accepted == [gap])
            #expect(review.stale.map(\.kind) == [.added])
        }

        @Test func `a module with a star lists every surface gap of its kind in that module, and the module's name alone lists none`() {
            let gaps = [
                Surface.Gap(kind: .missing, module: "CBox", symbol: "box_open", message: ""),
                Surface.Gap(kind: .missing, module: "CBox", symbol: "box_s.size", message: ""),
                Surface.Gap(kind: .different, module: "CBox", symbol: "box_close", message: ""),
                Surface.Gap(kind: .missing, module: "Box", symbol: "Box.value", message: ""),
            ]
            let whole = Accepted(readme: "## What differs from it\n\n- missing `CBox.*`: the C module is gone.\n").review(gaps)
            #expect(whole.accepted == Swift.Array(gaps.prefix(2)))
            #expect(whole.unlisted == Swift.Array(gaps.suffix(2)))
            #expect(whole.stale.isEmpty)
            let bare = Accepted(readme: "## What differs from it\n\n- missing `CBox`\n- missing `Gone.*`\n").review(gaps)
            #expect(bare.accepted.isEmpty)
            #expect(bare.stale.map(\.subject) == ["CBox", "Gone.*"])
        }

        @Test func `an oracle gap is listed by its target, its test or suite, or its file or directory, and the surface's items are left to the surface`() {
            let accepted = Accepted(
                readme: """
                    ## What differs from it

                    - target `MacroTests`
                    - test `BTests`
                    - compile `Tests/CTests`
                    - missing `Box.value`
                    """
            )
            let gaps = [
                Oracle.Gap(kind: .target, symbol: "MacroTests", message: ""),
                Oracle.Gap(kind: .test, symbol: "BTests.testOne", message: ""),
                Oracle.Gap(kind: .compile, file: "Tests/CTests/One.swift", symbol: "uuid", message: ""),
                Oracle.Gap(kind: .test, symbol: "ATests.testNew", message: ""),
            ]
            let review = accepted.review(gaps)
            #expect(review.accepted == Swift.Array(gaps.prefix(3)))
            #expect(review.unlisted == [gaps[3]])
            #expect(review.stale.isEmpty)
            #expect(Accepted(readme: Self.readme).review([Oracle.Gap]()).stale.map(\.subject) == ["ATests.testOld", "MacroTests"])
        }

        @Test func `a listed gap is written as listed, and a listed difference without a gap as a finding of kind listed`() {
            let subject = Oracle.Subject(
                repository: .init(owner: "rule-forks", name: "a-b"),
                revision: Git.Object.ID(rawValue: "abc0000000000000000000000000000000000000")!,
                upstream: "https://github.com/a/b",
                matches: "1.2.3"
            )
            let gap = Surface.Gap(kind: .missing, module: "Box", symbol: "Box.value", message: "")
            let review = Self.accepted.review([gap])
            #expect(Swift.Bool(gap.json(of: subject, in: review)["listed"]) == true)
            #expect(Swift.Bool(gap.json(of: subject)["listed"]) == false)
            let stale = review.stale.first?.json(of: subject)
            #expect(stale.flatMap { Swift.String($0["kind"]) } == "listed")
            #expect(stale.flatMap { Swift.String($0["symbol"]) } == "Box.count")
            #expect(Self.accepted.unchecked.first.flatMap { Swift.String($0.json(of: subject)["kind"]) } == "unchecked")
        }

        @Test func `a README with the line ends of Windows is read as one with those of Unix`() {
            #expect(Accepted(readme: Self.readme.replacing("\n", with: "\r\n")) == Self.accepted)
        }

        @Test(arguments: ["- missing", "- missing Box.value", "- missing ``: nothing", "- missing `Box", "- `Box` moved", "- 2nd `Box`: a number", "* mising `Box` was so"])
        func `an item without a kind and a named subject is not checked`(_ item: Swift.String) {
            #expect(Difference(item: item, line: 1) == Difference(kind: nil, line: 1, text: item))
        }

        @Test func `each kind of gap of the tests and of the surface has a kind of difference of its own name`() {
            let tests: [Oracle.Gap.Kind] = [.target, .compile, .test, .run]
            let surfaces: [Surface.Gap.Kind] = [.missing, .different, .relationship, .added, .spi]
            #expect(tests.map { Difference.Kind($0) } == [.target, .compile, .test, .run])
            #expect(surfaces.map { Difference.Kind($0) } == [.missing, .different, .relationship, .added, .spi])
            #expect(Difference.Kind.allCases.filter(\.oracle) == [.target, .compile, .test, .run])
            #expect(Difference.Kind.allCases.filter(\.surface) == [.missing, .different, .relationship, .added, .spi])
        }

        @Test func `a gap is listed by its own name and by each part above it, one without a file by none, and a run by nothing at all`() {
            #expect(Difference.subjects(of: Oracle.Gap(kind: .compile, file: "Tests/A/B.swift", message: "")) == ["Tests/A/B.swift", "Tests", "Tests/A"])
            #expect(Difference.subjects(of: Oracle.Gap(kind: .compile, message: "")) == [])
            #expect(Difference.subjects(of: Oracle.Gap(kind: .test, symbol: "A.B.c", message: "")) == ["A.B.c", "A", "A.B"])
            #expect(Difference.subjects(of: Oracle.Gap(kind: .run, message: "")) == nil)
        }

        static let subject = Oracle.Subject(
            repository: .init(owner: "rule-forks", name: "a-b"),
            revision: Git.Object.ID(rawValue: "abc0000000000000000000000000000000000000")!,
            upstream: "https://github.com/a/b",
            matches: "1.2.3"
        )

        @Test func `an item with a fault is written as unread, with what is wrong`() {
            let json = Difference(item: "- mising `Box`: a typing error.", line: 3).json(of: Self.subject)
            #expect(Swift.String(json["kind"]) == "unread")
            #expect(Swift.String(json["message"]).hasPrefix("README line 3: `mising` is no kind"))
        }

        @Test func `the place of a gap leaves out its round, and its message unless it is a run, and one without a file writes none`() {
            let test = Oracle.Gap(kind: .test, symbol: "A.b", message: "failed", round: 2)
            #expect(test.place == Oracle.Gap(kind: .test, symbol: "A.b", message: ""))
            #expect(Oracle.Gap(kind: .run, message: "ended", round: 2).place == Oracle.Gap(kind: .run, message: "ended"))
            #expect(Swift.String(test.json(of: Self.subject)["file"]).isEmpty)
            #expect(Swift.String(Oracle.Gap(kind: .compile, file: "A.swift", message: "").json(of: Self.subject)["file"]) == "A.swift")
        }

        static let failed = ["ExtrasBase64Tests.Base32Tests/base32DecodingArrayOfNulls()"]

        static let log = """
            ◇ Test run started.
            ✘ Test base32DecodingArrayOfNulls() recorded an issue at Base32Tests.swift:47:6: Caught error: invalidCharacter
            ✘ Test base32DecodingArrayOfNulls() failed after 0.113 seconds with 1 issue.
            ✘ Test run with 49 tests in 3 suites failed after 0.120 seconds with 1 issue.
            """

        static func accepted(_ item: Swift.String) -> Fleet.Fork.Accepted {
            .init(readme: "## What differs from swift-extras-base64 1.2.0\n\n- \(item): a length RFC 4648 does not produce\n")
        }

        @Test func `a failed test that the README lists is excused`() {
            let accepted = Self.accepted("test `ExtrasBase64Tests.Base32Tests.base32DecodingArrayOfNulls()`")
            #expect(accepted.excuses(Self.failed, exit: 1, log: Self.log, on: .windows))
            #expect(accepted.excuses(Self.failed, exit: 1, log: Self.log, on: .linux))
        }

        @Test func `a test listed for another platform is not excused`() {
            let accepted = Self.accepted("test `ExtrasBase64Tests.Base32Tests.base32DecodingArrayOfNulls()` on Linux")
            #expect(accepted.excuses(Self.failed, exit: 1, log: Self.log, on: .linux))
            #expect(!accepted.excuses(Self.failed, exit: 1, log: Self.log, on: .windows))
        }

        @Test func `a test the README does not list is not excused`() {
            let accepted = Self.accepted("test `ExtrasBase64Tests.Base32Tests.base32DecodingPadding()`")
            #expect(!accepted.excuses(Self.failed, exit: 1, log: Self.log, on: .windows))
        }

        @Test func `a run that trapped or did not end, or that names another failure, excuses nothing`() {
            let accepted = Self.accepted("test `ExtrasBase64Tests.Base32Tests`")
            #expect(accepted.excuses(Self.failed, exit: 1, log: Self.log, on: .linux))
            #expect(!accepted.excuses(Self.failed, exit: 1, log: Self.log + "\nFatal error: unwrapped nil", on: .linux))
            #expect(!accepted.excuses(Self.failed, exit: 1, log: Self.log + "\n◇ Test run started.", on: .linux))
            #expect(!accepted.excuses(Self.failed, exit: 1, log: Self.log + "\n✘ Test «unknown» recorded an issue: stray", on: .linux))
            #expect(!accepted.excuses(Self.failed, exit: 134, log: Self.log, on: .linux))
            #expect(!accepted.excuses([], exit: 1, log: Self.log, on: .linux))
        }

        @Test func `a difference the inventory states is read as the same item of a README`() throws {
            let items = [
                "missing `A.b`: gone", "test `A.c()` on macOS: as RFC 1 says", "allocates `A.d`: 3 against 2: held ready", "allocates `A.e`: three: held ready",
                "wrong `A.f`: x",
            ]
            let stated = Fleet.Fork.Accepted(stated: items)
            let read = Fleet.Fork.Accepted(readme: "## What differs from it\n\n" + items.map { "- \($0)\n" }.joined())
            #expect(stated.differences.map(\.text) == read.differences.map(\.text))
            #expect(stated.differences.map(\.kind) == read.differences.map(\.kind))
            #expect(stated.differences.map(\.platform) == read.differences.map(\.platform))
            #expect(stated.differences.map(\.fault) == read.differences.map(\.fault))
            #expect(stated.differences.map(\.held) == read.differences.map(\.held))
            #expect(
                stated.differences.first?.message
                    == "difference 1 in rule.codes' inventory: the inventory lists missing `A.b`, and the tool finds no such gap"
            )
        }
    }
#endif
