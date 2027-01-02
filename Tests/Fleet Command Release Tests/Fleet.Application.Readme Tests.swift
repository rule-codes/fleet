#if Command
    import Fleet_Command_Test_Support
    import Command
    import File_System
    import Git
    import Fleet
    import Fleet_CI_Validation
    import Fleet_Readme
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Readme {
        @Suite(.instance) struct Test {
            @Test(arguments: Fleet.CI.Validation.Readme.Family.allCases)
            func `the help names each family the check knows, with its meaning and how to choose it`(
                _ family: Fleet.CI.Validation.Readme.Family
            ) throws {
                let help = Fleet.Application.Readme.configuration.discussion
                #expect(help.contains("\n\(family): \(family.meaning). \(family.choice)"))
            }

            @Test func `the help says who writes a README and where --write is for`() {
                let help = Fleet.Application.Readme.configuration.discussion
                #expect(help.contains("No session writes or commits a README that the sweep writes"))
                #expect(help.contains("--write is for a person, and for a private repository"))
            }

            @Test(.hang) func `an interface record is stale when Sources or Package.swift changed since its commit`() async throws {
                typealias Fixture = Fleet.Application.Lint.Comparison.Fixture
                let fixture = try Fixture()
                let folder = "\(fixture.checkout)"
                func stale() async throws -> Swift.Bool {
                    try await Fleet.Application.Readme.stale(.init(sha: fixture.base, modules: []), in: folder) != nil
                }
                #expect(try await !stale())
                try Fixture.write("# kept\n", to: "README.md", in: fixture.checkout)
                try Fixture.commit("readme", at: fixture.checkout)
                #expect(try await !stale())
                try Fixture.write("// a manifest\n", to: "Package.swift", in: fixture.checkout)
                try Fixture.commit("manifest", at: fixture.checkout)
                #expect(try await stale())
                #expect(try await Fleet.Application.Readme.stale(nil, in: folder) == nil)
                #expect(try await Fleet.Application.Readme.stale(.init(sha: nil, modules: []), in: folder) == nil)
                await #expect(throws: Fleet::Fleet.Error.self) {
                    try await Fleet.Application.Readme.stale(.init(sha: Git.Object.ID(rawValue: Swift.String(repeating: "1", count: 40)), modules: []), in: folder)
                }
            }

            @Test func `a repository the inventory has no entry for is named in one line, with the option that gives another`() {
                let line = Fleet.Application.Readme.unlisted(.init(owner: "private-owner", name: "ledger"))
                #expect(!line.contains("\n"))
                #expect(line.contains("private-owner/ledger"))
                #expect(line.contains("--inventory"))
            }

            @Test func `the families are the letters and the exemption that the inventory may state`() {
                #expect(Fleet.CI.Validation.Readme.Family.allCases.map(\.description) == ["A", "C", "E", "F", "G", "vendored-upstream"])
            }

            @Test func `census's catalogue says what each package takes`() throws {
                let text = #"{"entries": [{"repository": "rule-codes/a", "takes": ["rule-codes/b", 1]}, {"takes": []}, {"repository": "rule-codes/b"}]}"#
                #expect(try Fleet.Application.Readme.takes(text) == ["rule-codes/a": ["rule-codes/b"], "rule-codes/b": []])
                #expect(throws: Fleet::Fleet.Error.self) { try Fleet.Application.Readme.takes("no json") }
                #expect(throws: Fleet::Fleet.Error.self) { try Fleet.Application.Readme.takes("{}") }
            }

            #if !os(Windows)
                @Test(.hang)
                func `the commit of a record is fetched when the checkout lacks it, and a checkout without a commit cannot be compared`() async throws {
                    let stage = try await Self.stage()
                    let first = try #require(Git.Object.ID(rawValue: try await Self.commit(stage)))
                    try stage.write("// another\n", to: "pair/Package.swift")
                    _ = try await Self.commit(stage)
                    let folder = "\(stage.root)/shallow"
                    func git(_ arguments: Swift.String...) async throws {
                        let ran = try await Fleet.Application.Sweep.Lint.run(["git"] + arguments)
                        #expect(ran.code == 0, "\(ran.err)")
                    }
                    try await git("clone", "-q", "--depth", "1", "file://\(stage.root)/pair", folder)
                    #expect(try await Fleet.Application.Readme.stale(.init(sha: first, modules: []), in: folder) == first.description)
                    try await git("-C", folder, "checkout", "-q", "--orphan", "unborn")
                    let error = await #expect(throws: Fleet::Fleet.Error.self) { try await Fleet.Application.Readme.stale(.init(sha: first, modules: []), in: folder) }
                    #expect(error.map { "\($0)".contains("git cannot compare \(first) with HEAD") } == true)
                }

                @Test(.hang) func `an address that no program can take is an error that names what was wanted`() async {
                    let error = await #expect(throws: Fleet::Fleet.Error.self) { try await Fleet.Application.Readme.fetched("a\0b", what: "the offer") }
                    #expect(error.map { "\($0)".contains("cannot run curl to fetch the offer: ") } == true)
                }

                @Test(.hang)
                func `outside a repository there is no earlier section, and a missing README is not the generated one`() async throws {
                    let stage = try await Self.stage()
                    try stage.write(#"{"modules": []}"#, to: "interface.json")
                    try stage.write(Self.manifest, to: "plain/Package.swift")
                    let ended = try await stage.run(["readme", "--repository", "rule-codes/pair", "--check", "--json"] + Self.files, exit: 1, in: "plain")
                    #expect(ended.out.hasPrefix(#"{"package":"rule-codes/pair","state":"red","README-GENERATED":1,"#))
                    #expect(ended.out.hasSuffix("\"law bullets\":0}\n"))
                }

                @Test(.hang)
                func `what a package beneath clashes with is said, and what the inventory says is left out is listed`() async throws {
                    let stage = try await Self.stage()
                    try stage.write(#"{"entries": [{"repository": "rule-codes/pair", "takes": ["rule-codes/either"]}]}"#, to: "catalogue.json")
                    try stage.write(
                        #"{"placement": [{"repository": "rule-codes/pair", "class": "atom", "excludes": [{"what": ["section 1"], "reason": "advice", "detail": "it asks nothing"}]}, {"repository": "rule-codes/either", "class": "atom", "clash": "other/swift-either Either Others"}]}"#,
                        to: "inventory.json"
                    )
                    let ended = try await stage.run(["readme", "--repository", "rule-codes/pair", "--catalogue", "../catalogue.json"] + Self.files, in: "pair")
                    #expect(ended.out.contains("other/swift-either"))
                    #expect(ended.out.contains("## Left out\n\n- "))
                    #expect(ended.out.contains("it asks nothing"))
                    let notice = "## Notice\n\nMIT, by another.\n"
                    try stage.write(Self.generated + "\n" + notice, to: "pair/README.md")
                    _ = try await Self.commit(stage)
                    try stage.write(Self.generated, to: "pair/README.md")
                    let kept = try await stage.run(["readme", "--repository", "rule-codes/pair"] + Self.files, in: "pair")
                    #expect(kept.out.contains("it asks nothing"))
                    #expect(kept.out.hasSuffix("\n" + notice))
                }

                static let manifest = """
                    let package = Package(
                        name: "pair",
                        platforms: [.macOS(.v27)],
                        products: [.library(name: "Pair", targets: ["Pair"])],
                        targets: [.target(name: "Pair")]
                    )

                    """

                static let git = """
                    set -e; cd "$1"; shift
                    export GIT_AUTHOR_NAME=a GIT_AUTHOR_EMAIL=a@example.com GIT_COMMITTER_NAME=a GIT_COMMITTER_EMAIL=a@example.com
                    [ -d .git ] || git init -q -b main .
                    git add .; git commit -q --allow-empty -m change; git rev-parse HEAD
                    """

                private static func commit(_ stage: Fleet.Application.Stage) async throws -> Swift.String {
                    let made = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", Self.git, "sh", "\(stage.root)/pair"])
                    #expect(made.code == 0, "\(made.err)")
                    return made.out.filter { !$0.isWhitespace }
                }

                private static func stage() async throws -> Fleet.Application.Stage {
                    let stage = try Fleet.Application.Stage()
                    try stage.write(Self.manifest, to: "pair/Package.swift")
                    try stage.write("public struct Pair {}\n", to: "pair/Sources/Pair/Pair.swift")
                    let head = try await Self.commit(stage)
                    try stage.write(
                        #"{"placement": [{"repository": "rule-codes/pair", "class": "atom", "description": "Use this package for two values.", "visibility": "public"}]}"#,
                        to: "inventory.json"
                    )
                    try stage.write(#"{"sha": "\#(head)", "modules": [{"module": "Pair", "symbols": [{"kind": "struct", "name": "Pair"}]}]}"#, to: "interface.json")
                    try stage.write(#"{"currency": "EUR", "tiers": [{"yearly": 1000}]}"#, to: "offer.json")
                    try stage.write(#"{"entries": [{"repository": "rule-codes/pair", "takes": []}]}"#, to: "catalogue.json")
                    return stage
                }

                static let files = ["--inventory", "../inventory.json", "--interface", "../interface.json", "--offer", "../offer.json"]

                private static func run(
                    _ stage: Fleet.Application.Stage,
                    _ options: Swift.String...,
                    exit code: Swift.Int32 = 0,
                    sourceLocation: SourceLocation = #_sourceLocation
                ) async throws -> Fleet.Application.Stage.Ended {
                    try await stage.run(["readme", "--repository", "rule-codes/pair"] + options, exit: code, in: "pair", sourceLocation: sourceLocation)
                }

                static let generated = """
                    # pair

                    Use this package for two values.

                    Class: atom.

                    Licence: AGPL 3.0 only, or the [commercial licence](https://rule.codes/licence), from €1,000 a year.

                    ## Install

                    - `.package(url: "https://github.com/rule-codes/pair", branch: "main")`
                    - `.product(name: "Pair", package: "pair")`

                    ## Products

                    - `Pair` (library)

                    ## Platforms

                    - macOS 27

                    ## Interface

                    ### Pair

                    - `Pair` (struct)

                    """

                @Test(.hang)
                func `the README is printed, written, and then found to be the generated one`() async throws {
                    let stage = try await Self.stage()
                    let printed = try await stage.run(["readme", "--repository", "rule-codes/pair", "--catalogue", "../catalogue.json"] + Self.files, in: "pair")
                    #expect(printed.out == Self.generated)
                    let written = try await stage.run(["readme", "--repository", "rule-codes/pair", "--write"] + Self.files, in: "pair")
                    #expect(written.out.isEmpty)
                    #expect(try stage.text("pair/README.md") == Self.generated)
                    let checked = try await stage.run(["readme", "--repository", "rule-codes/pair", "--check"] + Self.files, in: "pair")
                    #expect(checked.out.isEmpty)
                }

                @Test(.hang)
                func `a README with text of its own is left as it is, and each finding is counted`() async throws {
                    let stage = try await Self.stage()
                    let own = Self.generated.replacing("## Install", with: "By hand.\n\n## Install")
                    try stage.write(own, to: "pair/README.md")
                    let refused = try await stage.run(["readme", "--repository", "rule-codes/pair", "--write"] + Self.files, exit: 2, in: "pair")
                    #expect(refused.err.contains("README.md holds text the generator does not write"))
                    #expect(try stage.text("pair/README.md") == own)
                    let checked = try await stage.run(["readme", "--repository", "rule-codes/pair", "--check"] + Self.files, exit: 1, in: "pair")
                    #expect(checked.out.hasPrefix("rule-codes/pair\tREADME-GENERATED\t"))
                    #expect(checked.out.contains("\nrule-codes/pair\tREADME-HANDWRITTEN\t"))
                    let counted = try await stage.run(["readme", "--repository", "rule-codes/pair", "--check", "--json"] + Self.files, exit: 1, in: "pair")
                    #expect(
                        counted.out
                            == #"{"package":"rule-codes/pair","state":"red","README-GENERATED":1,"README-INTERFACE-STALE":0,"README-NOTICE":0,"README-START":0,"README-LEFT-OUT":0,"README-HANDWRITTEN":1,"README-INDEPENDENCE":0,"handwritten":"`By hand.`","law functions":0,"law bullets":0}"#
                            + "\n"
                    )
                }

                @Test(.hang)
                func `in a README with text of its own only the licence line the generator wrote is renewed`() async throws {
                    let stage = try await Self.stage()
                    try stage.write(#"{"currency": "EUR", "tiers": [{"yearly": 2000}]}"#, to: "offer.json")
                    let own = Self.generated.replacing("- `Pair` (library)", with: "- `Pair` (library), for two values")
                    try stage.write(own, to: "pair/README.md")
                    let refused = try await Self.run(stage, "--write", "--inventory", "../inventory.json", "--interface", "../interface.json", "--offer", "../offer.json", exit: 2)
                    #expect(refused.err.contains("so --write renews its licence line and leaves the rest as it is: ``- `Pair` (library), for two values``."))
                    let renewed = own.replacing("€1,000", with: "€2,000")
                    #expect(try stage.text("pair/README.md") == renewed)
                    let checked = try await stage.run(["readme", "--repository", "rule-codes/pair", "--check"] + Self.files, exit: 1, in: "pair")
                    #expect(checked.out.contains("\nrule-codes/pair\tREADME-HANDWRITTEN\t"))
                    let worded = own.replacing("from €1,000 a year.", with: "from €1,000 a year, or ask.")
                    try stage.write(worded, to: "pair/README.md")
                    _ = try await stage.run(["readme", "--repository", "rule-codes/pair", "--write"] + Self.files, exit: 2, in: "pair")
                    #expect(try stage.text("pair/README.md") == worded)
                    try stage.write(#"{"placement": [{"repository": "rule-codes/pair", "class": "atom", "visibility": "private"}]}"#, to: "inventory.json")
                    try stage.write(own, to: "pair/README.md")
                    _ = try await stage.run(["readme", "--repository", "rule-codes/pair", "--write"] + Self.files, exit: 2, in: "pair")
                    #expect(try stage.text("pair/README.md") == own)
                }

                @Test(.hang)
                func `a licence line is renewed also where the interface record is of other sources`() async throws {
                    let stage = try await Self.stage()
                    try stage.write(#"{"currency": "EUR", "tiers": [{"yearly": 2000}]}"#, to: "offer.json")
                    let own = Self.generated.replacing("- `Pair` (library)", with: "- `Pair` (library), for two values")
                    try stage.write(own, to: "pair/README.md")
                    try stage.write("public struct Pair { public init() {} }\n", to: "pair/Sources/Pair/Pair.swift")
                    _ = try await Self.commit(stage)
                    let refused = try await stage.run(["readme", "--repository", "rule-codes/pair", "--write"] + Self.files, exit: 2, in: "pair")
                    #expect(refused.err.contains("the interface record is of "))
                    #expect(try stage.text("pair/README.md") == own.replacing("€1,000", with: "€2,000"))
                }

                @Test(.hang)
                func `a section that an earlier commit held comes back, and its loss is a finding`() async throws {
                    let stage = try await Self.stage()
                    let notice = "## Notice\n\nMIT, by another.\n"
                    try stage.write(Self.generated + "\n" + notice, to: "pair/README.md")
                    _ = try await Self.commit(stage)
                    try stage.write(Self.generated, to: "pair/README.md")
                    let kept = try await stage.run(["readme", "--repository", "rule-codes/pair"] + Self.files, in: "pair")
                    #expect(kept.out == Self.generated + "\n" + notice)
                    try stage.write(Self.generated, to: "pair/README.md")
                    _ = try await Self.commit(stage)
                    let printed = try await stage.run(["readme", "--repository", "rule-codes/pair"] + Self.files, in: "pair")
                    #expect(printed.out == Self.generated + "\n" + notice)
                    let checked = try await stage.run(["readme", "--repository", "rule-codes/pair", "--check"] + Self.files, exit: 1, in: "pair")
                    #expect(checked.out.contains("rule-codes/pair\tREADME-NOTICE\t"))
                    try stage.write(printed.out, to: "pair/README.md")
                    let green = try await stage.run(["readme", "--repository", "rule-codes/pair", "--check", "--json"] + Self.files, in: "pair")
                    #expect(green.out.hasPrefix(#"{"package":"rule-codes/pair","state":"green","README-GENERATED":0,"#))
                    #expect(green.out.contains(#""handwritten":null"#))
                }

                @Test(.hang)
                func `an interface record of other sources stops the generator, and is a finding of the check`() async throws {
                    let stage = try await Self.stage()
                    try stage.write("public struct Pair { public init() {} }\n", to: "pair/Sources/Pair/Pair.swift")
                    _ = try await Self.commit(stage)
                    let stopped = try await stage.run(["readme", "--repository", "rule-codes/pair"] + Self.files, exit: 2, in: "pair")
                    #expect(stopped.err.contains("and Sources or Package.swift changed since; wait for the next sweep"))
                    let checked = try await stage.run(["readme", "--repository", "rule-codes/pair", "--check"] + Self.files, exit: 1, in: "pair")
                    #expect(checked.out.hasPrefix("rule-codes/pair\tREADME-INTERFACE-STALE\t"))
                }

                @Test(.hang)
                func `a target that is mostly generated and is no product is listed by its count`() async throws {
                    let stage = try await Self.stage()
                    try stage.write(
                        Self.manifest.replacing(#"targets: [.target(name: "Pair")]"#, with: #"targets: [.target(name: "Pair"), .target(name: "Codes")]"#),
                        to: "pair/Package.swift"
                    )
                    try stage.write("public struct One {}\n", to: "pair/Sources/Codes/Generated/Codes.swift")
                    try stage.write(
                        #"{"modules": [{"module": "Codes", "symbols": [{"kind": "struct", "name": "One"}, {"kind": "struct", "name": "Two"}]}]}"#,
                        to: "interface.json"
                    )
                    let ended = try await stage.run(["readme", "--repository", "rule-codes/pair"] + Self.files, in: "pair")
                    #expect(ended.out.contains("### Codes\n\n- `2` (generated declarations)\n"))
                }

                @Test(.hang)
                func `a --repository that is not the checkout's origin is refused, and the error names both`() async throws {
                    let stage = try await Self.stage()
                    func git(_ arguments: Swift.String...) async throws {
                        let ran = try await Fleet.Application.Sweep.Lint.run(["git"] + arguments)
                        #expect(ran.code == 0, "\(ran.err)")
                    }
                    let pair = "\(stage.root)/pair"
                    try await git("-C", pair, "remote", "add", "origin", "https://github.com/rule-codes/either.git")
                    let refused = try await stage.run(["readme", "--repository", "rule-codes/pair", "--write"] + Self.files, exit: 2, in: "pair")
                    #expect(refused.err.contains("--repository names rule-codes/pair, and the origin of this checkout is rule-codes/either; "))
                    #expect(try !stage.exists("pair/README.md"))
                    try await git("-C", pair, "remote", "set-url", "origin", "git@github.com:Rule-Codes/Pair.git")
                    let printed = try await stage.run(["readme", "--repository", "rule-codes/pair"] + Self.files, in: "pair")
                    #expect(printed.out == Self.generated)
                    try await git("clone", "-q", pair, "\(stage.root)/clone")
                    let followed = try await stage.run(["readme", "--repository", "rule-codes/pair"] + Self.files, in: "clone")
                    #expect(followed.out == Self.generated)
                    let other = try await stage.run(["readme", "--repository", "rule-codes/either"] + Self.files, exit: 2, in: "clone")
                    #expect(other.err.contains("the origin of this checkout is Rule-Codes/Pair; "))
                }

                @Test(.hang)
                func `a suite is found by the name of a file of a workflow and by the words in it`() throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.write("run: wycheproof\n", to: "pair/.github/workflows/ci.yml")
                    try stage.write("test262\n", to: "pair/Tests/bogo/notes")
                    let found = try Fleet.Application.Readme.suites(in: "\(stage.root)/pair").map(\.name)
                    #expect(found == ["BoGo", "Wycheproof"])
                }

                @Test
                func `an inventory that is not given is called the public one`() throws {
                    let pair = try #require(Fleet.Repository.Slug("rule-codes/pair"))
                    #expect(Fleet.Application.Readme.unlisted(pair, in: "").hasPrefix("the public inventory has no entry for rule-codes/pair, as for every private repository; "))
                    #expect(Fleet.Application.Readme.unlisted(pair, in: "saved.json").hasPrefix("saved.json has no entry for rule-codes/pair; "))
                }

                @Test(
                    .hang,
                    arguments: [
                        ("echo broken >&2; exit 1", "swift package describe failed: broken"),
                        ("echo x", "cannot read what swift package describe printed: "),
                    ]
                )
                func `a package that swift cannot describe stops the reading of the checkout`(script: Swift.String, says: Swift.String) async throws {
                    let stage = try await Self.stage()
                    try stage.tool("swift", script)
                    let ended = try await Self.run(stage, "--local", "--inventory", "../inventory.json", exit: 2)
                    #expect(ended.err.contains(says))
                }

                @Test(.hang)
                func `a module that the description does not name is left out, and a description of no target names none`() async throws {
                    let stage = try await Self.stage()
                    try stage.tool("swift", "case \"$*\" in *describe*) cat '\(stage.root)/described.json';; *) echo 'Files written to \(stage.root)/graphs';; esac")
                    let pair = (name: "Pair", file: "\(stage.root)/pair/Sources/Pair/Pair.swift")
                    try stage.write(Self.graph(of: "Alone", declaring: [pair]), to: "graphs/Alone.symbols.json")
                    try stage.write(Self.graph(of: "Pair", declaring: [pair]), to: "graphs/Pair.symbols.json")
                    try stage.write(#"{"targets": [{"c99name": "Pair", "path": "Sources/Pair"}]}"#, to: "described.json")
                    let out = try await Self.run(stage, "--local", "--inventory", "../inventory.json").out
                    #expect(out.contains("### Pair\n\n- `Pair` (struct)\n"))
                    #expect(!out.contains("Alone"))
                    try stage.write("{}", to: "described.json")
                    #expect(try await !Self.run(stage, "--local", "--inventory", "../inventory.json").out.contains("## Interface"))
                }

                @Test(.hang)
                func `the operations of a declared interface are listed`() async throws {
                    let stage = try await Self.stage()
                    try stage.write("@Interface\nstruct Orders: Orders.Interface {\n    protocol Interface {\n        func cancel(id: Int) async\n    }\n}\n", to: "pair/Sources/Pair/Orders.swift")
                    let ended = try await stage.run(["readme", "--repository", "rule-codes/pair"] + Self.files, in: "pair")
                    #expect(ended.out.contains("### `Orders`\n\n- `cancel"))
                }

                @Test(.hang)
                func `a repository without a row is named, and a release names its version`() async throws {
                    let stage = try await Self.stage()
                    try stage.write(#"{"placement": [{"repository": "rule-codes/other", "class": "atom"}]}"#, to: "inventory.json")
                    let ended = try await stage.run(["readme", "--repository", "rule-codes/pair", "--released", "0.1.0"] + Self.files, in: "pair")
                    #expect(ended.err.contains("rule codes readme: the public inventory has no entry for rule-codes/pair, "))
                    #expect(ended.out.contains(#"from: "0.1.0""#))
                    #expect(!ended.out.contains("Class: "))
                }

                private static func graph(of module: Swift.String, declaring symbols: [(name: Swift.String, file: Swift.String)]) -> Swift.String {
                    let declared = symbols.map { symbol in
                        """
                        {"kind": {"identifier": "swift.struct", "displayName": "Structure"}, "identifier": {"precise": "s:\(symbol.name)V", "interfaceLanguage": "swift"},
                         "pathComponents": ["\(symbol.name)"], "names": {"title": "\(symbol.name)"}, "accessLevel": "public",
                         "location": {"uri": "file://\(symbol.file)", "position": {"line": 0, "character": 0}}}
                        """
                    }
                    return """
                        {"metadata": {"formatVersion": {"major": 0, "minor": 6, "patch": 0}, "generator": "swift"}, "module": {"name": "\(module)", "platform": {}},
                         "symbols": [\(declared.joined(separator: ", "))], "relationships": []}
                        """
                }

                @Test(.hang)
                func `with --local the interface is read from the checkout, and the inventory gives the rest, for a private repository from a saved answer`() async throws {
                    let stage = try await Self.stage()
                    try stage.tool("curl", "echo 'the server is gone' >&2; exit 22")
                    try stage.tool("swift", "case \"$*\" in *describe*) cat '\(stage.root)/described.json';; *) echo 'Files written to \(stage.root)/graphs';; esac")
                    try stage.write(
                        #"{"targets": [{"c99name": "Pair", "path": "Sources/Pair"}, {"c99name": "Over", "path": "Sources/Over"}, {"c99name": "Pair_Test_Support", "path": "Tests/Support"}]}"#,
                        to: "described.json"
                    )
                    let pair = (name: "Pair", file: "\(stage.root)/pair/Sources/Pair/Pair.swift")
                    let law = (name: "Law", file: "\(stage.root)/pair/Tests/Support/Law.swift")
                    try stage.write(Self.graph(of: "Over", declaring: [pair]), to: "graphs/Over.symbols.json")
                    try stage.write(Self.graph(of: "Pair", declaring: [pair]), to: "graphs/Pair.symbols.json")
                    try stage.write(Self.graph(of: "Pair_Test_Support", declaring: [pair, law]), to: "graphs/Pair_Test_Support.symbols.json")
                    let ended = try await Self.run(stage, "--local", "--inventory", "../inventory.json")
                    let both = Self.generated + "\n### Pair_Test_Support\n\n- `Law` (struct)\n"
                    #expect(ended.out == both.replacing(", from €1,000 a year", with: ""))
                    let priced = try await Self.run(stage, "--local", "--inventory", "../inventory.json", "--offer", "../offer.json")
                    #expect(priced.out == both)
                    #expect(try !stage.calls.contains { $0.hasPrefix("curl") })
                    func answered(_ repository: Swift.String) -> Swift.String {
                        #"[{"repository": "\#(repository)", "visibility": "private", "description": "Two values.", "statement": {"class": null, "vendor": "Pairs", "excludes": [{"what": ["section 1"], "reason": "advice", "detail": "It asks nothing."}]}, "computed": "atom"}]"#
                    }
                    try stage.write(answered("rule-codes/pair"), to: "answer.json")
                    let own = try await Self.run(stage, "--local", "--inventory", "../answer.json")
                    #expect(own.out.contains("\nAn unofficial interface for the Pairs API. "))
                    #expect(own.out.contains("\nTwo values.\n\nClass: atom.\n"))
                    #expect(!own.out.contains("Licence: "))
                    #expect(own.out.hasSuffix("\n## Left out\n\n- Section 1: advice that code cannot carry out. It asks nothing.\n"))
                    try stage.write(answered("rule-codes/other"), to: "answer.json")
                    let absent = try await Self.run(stage, "--local", "--inventory", "../answer.json", exit: 2)
                    #expect(absent.err.contains("../answer.json has no entry for rule-codes/pair; save what the signed-in tool census_placement answers for it"))
                    #expect(try !stage.calls.contains { $0.hasPrefix("curl") })
                    let unreached = try await Self.run(stage, "--local", exit: 2)
                    #expect(unreached.err.contains("cannot read rule.codes' inventory from https://rule.codes/repositories/placement.json"))
                    #expect(unreached.err.contains("the server is gone; give a copy with --inventory <path>"))
                }

                @Test(.hang)
                func `without copies everything is fetched from rule.codes, and a missing interface is left out`() async throws {
                    let stage = try await Self.stage()
                    try stage.tool(
                        "curl",
                        """
                        for last; do :; done
                        case "$last" in
                          */licence.json) cat ../offer.json; printf '\\n200';;
                          */interface.json) printf 'gone\\n404';;
                          */placement.json) cat ../inventory.json;;
                          */ready.json) cat ../ready.json 2> /dev/null || echo '[]';;
                          *) cat ../catalogue.json;;
                        esac
                        """
                    )
                    let ended = try await Self.run(stage)
                    #expect(ended.out.hasPrefix("# pair\n\n"))
                    #expect(ended.out.contains(", from €1,000 a year."))
                    #expect(!ended.out.contains("## Interface"))
                    let script = try stage.text("bin/curl.sh")
                    try stage.write(script.replacing("printf 'gone\\n404';;", with: "cat ../interface.json; printf '\\n200';;"), to: "bin/curl.sh")
                    #expect(try await Self.run(stage).out.hasSuffix("## Interface\n\n### Pair\n\n- `Pair` (struct)\n"))
                    try stage.write(#"[{"repository": "rule-codes/pair", "tag": {"name": "0.2.0", "head": "0000000000000000000000000000000000000000"}}]"#, to: "ready.json")
                    #expect(try await Self.run(stage).out.contains(".upToNextMinor(from: \"0.2.0\")"))
                    try stage.tool("curl", "printf 'gone\\n404'")
                    let unoffered = try await Self.run(stage, exit: 2)
                    #expect(unoffered.err.contains("licence.json answers 404"))
                }

                @Test(.hang, arguments: [("printf 'x\\n500'", "HTTP 500"), ("exit 7", "curl ended "), ("printf 200", "curl ended ")])
                func `an answer that does not come whole is no answer`(script: Swift.String, says: Swift.String) async throws {
                    let stage = try await Self.stage()
                    try stage.tool("curl", script)
                    let ended = try await Self.run(stage, exit: 2)
                    #expect(ended.err.contains("cannot fetch https://rule.codes/licence.json: \(says)"))
                }

                @Test(
                    .hang,
                    arguments: [
                        (["--repository", "pair"], "give --repository owner/name"),
                        (["--repository", "rule-codes/pair", "--write", "--check"], "give --write or --check, not both"),
                        (["--repository", "rule-codes/pair", "--local", "--interface", "a"], "give --local or --interface, not both"),
                        (["--repository", "rule-forks/pair", "--local"], "give neither --local nor --released"),
                        (["--repository", "rule-forks/pair", "--released", "0.1.0"], "give neither --local nor --released"),
                    ]
                )
                func `options that do not go together are refused`(options: [Swift.String], says: Swift.String) async throws {
                    let stage = try Fleet.Application.Stage()
                    let ended = try await stage.run(["readme"] + options, exit: 2)
                    #expect(ended.err.contains("rule codes readme: "))
                    #expect(ended.err.contains(says))
                }

                private static func forked() async throws -> Fleet.Application.Stage {
                    let stage = try await Self.stage()
                    try stage.write(
                        #"{"placement": [{"repository": "rule-forks/pair", "class": "fork", "upstream": "https://github.com/other/pair", "matches": "1.2.3"}, {"repository": "rule-forks/bare", "class": "fork"}]}"#,
                        to: "inventory.json"
                    )
                    try stage.write("GNU Affero General Public License\n", to: "pair/LICENSE")
                    try stage.write("Apache License, Version 2.0\n", to: "pair/LICENSE-APACHE")
                    try stage.write("a notice\n", to: "pair/NOTICE")
                    try stage.write(#"{"full_name": "other/pair", "license": {"spdx_id": "Apache-2.0"}}"#, to: "original.json")
                    return stage
                }

                static let copies = ["--inventory", "../inventory.json", "--offer", "../offer.json"]

                @Test(.hang)
                func `the README of a fork is written, keeps a person's text and is then found to be the generated one`() async throws {
                    let stage = try await Self.forked()
                    try stage.write("By hand.\n", to: "pair/README.md")
                    let options = ["readme", "--repository", "rule-forks/pair", "--original", "../original.json"] + Self.copies
                    let checked = try await stage.run(options + ["--check", "--json"], exit: 1, in: "pair")
                    #expect(checked.out.hasPrefix(#"{"package":"rule-forks/pair","state":"red","README-GENERATED":1,"README-INTERFACE-STALE":0,"#))
                    #expect(checked.out.contains(#""README-HANDWRITTEN":0,"README-INDEPENDENCE":0,"handwritten":null"#))
                    let written = try await stage.run(options + ["--write"], in: "pair")
                    #expect(written.out.isEmpty)
                    let text = try stage.text("pair/README.md")
                    #expect(text.hasPrefix("# pair\n\nA fork of [other/pair](https://github.com/other/pair) 1.2.3: its API over rule.codes' packages. Not affiliated with other.\n\n"))
                    #expect(text.contains("(`LICENSE-APACHE` and `NOTICE`)"))
                    #expect(text.contains("which is not on sale yet.\n\nBy hand.\n\n## Use it in place of the original\n"))
                    #expect(try await stage.run(options, in: "pair").out == text)
                    let green = try await stage.run(options + ["--check", "--json"], in: "pair")
                    #expect(green.out.hasPrefix(#"{"package":"rule-forks/pair","state":"green","README-GENERATED":0,"#))
                    let edited = text.replacing("// This fork\n", with: "// This fork\nmine\n")
                    try stage.write(edited, to: "pair/README.md")
                    let refused = try await stage.run(options + ["--write"], exit: 2, in: "pair")
                    #expect(refused.err.contains("README.md holds text in a part that the generator writes, so --write leaves the file as it is: `mine`"))
                    #expect(try stage.text("pair/README.md") == edited)
                    let named = try await stage.run(options + ["--check", "--json"], exit: 1, in: "pair")
                    #expect(named.out.contains(#""README-HANDWRITTEN":1,"README-INDEPENDENCE":0,"handwritten":"`mine`""#))
                }

                @Test(.hang)
                func `GitHub is asked for the original, through gh and else without it`() async throws {
                    let stage = try await Self.forked()
                    let options = ["readme", "--repository", "rule-forks/pair"] + Self.copies
                    try stage.tool("gh", "cat ../original.json")
                    #expect(try await stage.run(options, in: "pair").out.contains("under the Apache 2.0 licence, and"))
                    #expect(try stage.calls.contains("gh api repos/other/pair"))
                    try stage.tool("gh", "exit 1")
                    try stage.tool("curl", "printf '%s\\n200' '{\"full_name\": \"rule-forks/pair\"}'")
                    #expect(try await stage.run(options, in: "pair").out.contains("\npair 1.2.3 by other, maintained in rule-forks: "))
                    #expect(try stage.calls.contains { $0.hasPrefix("curl ") && $0.hasSuffix(" https://api.github.com/repos/other/pair") })
                    try stage.tool("curl", "printf 'gone\\n404'")
                    let gone = try await stage.run(options, exit: 2, in: "pair")
                    #expect(gone.err.contains("GitHub has no repository other/pair, which the inventory names as the original"))
                }

                @Test(.hang)
                func `a repository of rule-forks without an original has nothing to judge, and none is written`() async throws {
                    let stage = try await Self.forked()
                    let options = ["readme", "--repository", "rule-forks/bare"] + Self.copies
                    let shown = try await stage.run(options + ["--check"], in: "pair")
                    #expect(shown.out.hasPrefix("rule-forks/bare\trule.codes' inventory names no original of this repository"))
                    let counted = try await stage.run(options + ["--check", "--json"], in: "pair")
                    #expect(counted.out.hasPrefix(#"{"package":"rule-forks/bare","state":"empty","#))
                    let refused = try await stage.run(options + ["--write"], exit: 2, in: "pair")
                    #expect(refused.err.contains("inventory names no original"))
                }
            #endif
        }
    }
#endif
