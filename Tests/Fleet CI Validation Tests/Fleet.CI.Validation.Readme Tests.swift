#if Command
    import Fleet
    import Fleet_Test_Support
    import Testing

    import struct Swift.String

    @testable import Fleet_CI_Validation

    extension Fleet.CI.Validation.Readme {
        @Suite(.instance)
        struct Test {
            @Test func `a declared exemption emits nothing`() throws {
                let repository = Scratch()
                repository.write("no H1 at all\n", to: "README.md")
                #expect(Fleet.CI.Validation.Readme(family: .vendored).findings(in: repository.subject).isEmpty)
            }

            @Test func `an unset family is a finding not a pass`() throws {
                let repository = Scratch()
                repository.write("# Title\n", to: "README.md")
                let findings = Fleet.CI.Validation.Readme(family: nil).findings(in: repository.subject)
                #expect(findings.map(\.rule) == ["README-family-unset"])
            }

            @Test func `an unstated family is E where the package offers a product`() {
                typealias Family = Fleet.CI.Validation.Readme.Family
                #expect(Family.holding(stated: nil, offersProduct: true) == .package)
                #expect(Family.holding(stated: nil, offersProduct: false) == nil)
                #expect(Family.holding(stated: "A", offersProduct: true) == .free)
                #expect(Family.holding(stated: "unknown", offersProduct: true) == nil)
            }

            @Test func `a missing family E readme is a presence finding`() throws {
                let repository = Scratch()
                let findings = Fleet.CI.Validation.Readme(family: .package).findings(in: repository.subject)
                #expect(findings.map(\.rule) == ["README-presence"])
                #expect(findings.first?.message.contains("family=E") == true)
            }

            @Test func `a missing readme is no finding where the sweep writes it, except an organization page`() throws {
                let repository = Scratch()
                #expect(Fleet.CI.Validation.Readme(family: .package, swept: true).findings(in: repository.subject).isEmpty)
                #expect(Fleet.CI.Validation.Readme(family: .profile, swept: true).findings(in: repository.subject).map(\.rule) == ["README-presence"])
            }

            @Test func `a missing family F readme is a namespace reservation`() throws {
                let repository = Scratch()
                #expect(Fleet.CI.Validation.Readme(family: .placeholder).findings(in: repository.subject).isEmpty)
            }

            @Test func `the org dot-github repo reads its profile at repo root`() throws {
                let repository = Scratch(repository: .init(owner: "rule-codes", name: ".github"))
                repository.write("# Org\n\nProfile.\n", to: "profile/README.md")
                #expect(Fleet.CI.Validation.Readme(family: .profile).findings(in: repository.subject).isEmpty)
            }

            @Test func `any other repo reads the nested org-relative path`() throws {
                let repository = Scratch(repository: .init(owner: "rule-codes", name: "other"))
                repository.write(
                    "# Org\n\n## Installation\n\nforbidden\n",
                    to: ".github/profile/README.md"
                )
                let findings = Fleet.CI.Validation.Readme(family: .profile).findings(in: repository.subject)
                #expect(findings.map(\.rule) == ["README-117"])
            }

            func findings(_ profile: String, repository: Fleet::Fleet.Repository.Slug = .init(owner: "rule-law", name: ".github")) throws -> [Fleet.CI.Validation.Finding] {
                let temporary = Scratch(repository: repository)
                temporary.write(profile, to: "profile/README.md")
                return Fleet.CI.Validation.Readme(family: .profile).findings(in: temporary.subject)
            }

            @Test func `a start here section is the one allowed`() throws {
                #expect(try findings("# Org\n\nUse this.\n\n## Start here\n\n- a\n").isEmpty)
            }

            @Test func `any other section is a finding`() throws {
                #expect(try findings("# Org\n\n## License\n\nApache.\n").map(\.rule) == ["README-117"])
            }

            @Test func `a code block is a finding`() throws {
                #expect(try findings("# Org\n\n```swift\nlet a = 1\n```\n").map(\.rule) == ["README-117"])
            }

            @Test func `the control organization's profile is not bound`() throws {
                #expect(try findings("# Org\n\n## CI\n\nText.\n", repository: .init(owner: "rule-codes", name: ".github")).isEmpty)
            }

            func rules(_ readme: String) throws -> [Fleet.CI.Validation.Code] {
                let temporary = Scratch(repository: .init(owner: "rule-codes", name: "swift-example"))
                temporary.write(readme, to: "README.md")
                return Fleet.CI.Validation.Readme(family: .package).findings(in: temporary.subject).map(\.rule)
            }

            @Test func `the finished shape has no findings`() throws {
                #expect(try rules("# swift-example\n\nUse this.\nSecond line.\n\n## Laws\n\n- A law.\n").isEmpty)
            }

            @Test func `no laws section is fine`() throws {
                #expect(try rules("# swift-example\n\nUse this.\n").isEmpty)
            }

            @Test func `a title that isn't the repository's name is a finding`() throws {
                #expect(try rules("# Example\n\nUse this.\n") == ["README-161"])
            }

            @Test func `the generated shape has no findings`() throws {
                #expect(try rules("# swift-example\n\nUse this.\n\nClass: atom.\n\n## Products\n\n- `Example` (library)\n").isEmpty)
            }

            @Test func `text after the laws heading doesn't count`() throws {
                #expect(try rules("# swift-example\n\nUse this.\n\n## Laws\n\nIntro.\n\nMore.\n").isEmpty)
            }

            func messages(
                _ readme: String,
                _ family: Fleet.CI.Validation.Readme.Family = .free
            ) throws -> [String] {
                let temporary = Scratch(repository: .init(owner: "rule-codes", name: "example"))
                temporary.write(readme, to: "README.md")
                return Fleet.CI.Validation.Readme(family: family).findings(in: temporary.subject).map { "\($0.rule) \($0.message)" }
            }

            @Test func `a readme of its own shape needs one title, on its first line`() throws {
                #expect(try messages("# Title\n\nText.\n").isEmpty)
                #expect(try messages("\n \n# Title\n").isEmpty)
                #expect(try messages("# A\n\n# B\n") == ["README-017 README.md: 2 H1 headings found; exactly one required"])
                #expect(try messages("") == ["README-017 README.md: missing H1 title (first heading must be `# `)"])
                #expect(
                    try messages("It's \"text\"\n") == [
                        "README-017 README.md: missing H1 title (first heading must be `# `)",
                        "README-017 README.md: first non-empty line is not H1 (got 'It\\'s \"text\"')",
                    ]
                )
            }

            @Test func `a comment in a code block is no title and a citation there is no finding`() throws {
                #expect(try messages("# Title\n\n```bash\n# Required\nrun [README-001]\n```\n\nEnd.\n").isEmpty)
            }

            @Test func `a cited rule of the internal texts is a finding, a cited standard is not`() throws {
                #expect(
                    try messages("# Title\n\nHonours [PLAT-ARCH-008e] and [ARCH-LAYER-007].\n") == [
                        "README-026 README.md: contains internal rule-ID citation [PLAT-ARCH-008e] (forbidden in published READMEs)"
                    ]
                )
                #expect(try messages("# Title\n\n[RFC-7231] and [ISO-8601]\n").isEmpty)
            }

            @Test func `a readme of a process holds no installation, badges, quick start or more than 80 lines`() throws {
                let text = "![badge](a)\n# Process\n## Installation\n## Quick Start\n" + String(repeating: "x\n", count: 77)
                #expect(
                    try messages(text, .process) == [
                        "README-017 README.md: first non-empty line is not H1 (got '![badge](a)')",
                        "README-137 README.md: process README has `## Installation` section (forbidden)",
                        "README-137 README.md: process README has badges (forbidden)",
                        "README-137 README.md: process README has `## Quick Start` (forbidden)",
                        "README-138 README.md: process README is 81 lines (>80 suggests content should relocate per [README-138])",
                    ]
                )
                #expect(try messages("# Process\n" + String(repeating: "x\n", count: 79), .process).isEmpty)
            }

            @Test func `a readme of a package has no plan of its own`() throws {
                #expect(
                    try messages("# example\n\n## Roadmap\n## TODO\n## Changelog\n", .package) == [
                        "README-016 README.md: contains forbidden section '## Roadmap'",
                        "README-016 README.md: contains forbidden section '## TODO'",
                        "README-016 README.md: contains forbidden section '## Changelog'",
                    ]
                )
                #expect(
                    try messages("# other\n", .package) == ["README-161 README.md: first line is '# other'; it must be `# example`"]
                )
            }

            @Test func `a reserved name states one of the known statuses and nothing more`() throws {
                #expect(try messages("# Name\n\n> **Status: Archived**\n\n## License\n\nText.\n", .placeholder).isEmpty)
                #expect(try messages("# Name\n\nNo status.\n", .placeholder).isEmpty)
                #expect(
                    try messages("# Name\n\n> **Status: Soon**\n\n## Use\n## More\n", .placeholder) == [
                        "README-150 README.md: Family F README has extra ## sections (first: '## Use'); should be H1 + status blockquote only",
                        "README-151 README.md: Family F status 'Soon' not in canonical set "
                            + "['Archived', 'Namespace-reservation', 'Pre-implementation', 'Unnecessary']",
                    ]
                )
            }

            @Test func `a section of a profile is named whole, at every depth`() throws {
                #expect(
                    try findings("# Org\n\n### Deep \n").map(\.message) == [
                        "README.md: contains section '### Deep'; a profile's only section is `## Start here`"
                    ]
                )
            }

            @Test func `a readme that cannot be read is a finding, not a pass`() throws {
                let temporary = Scratch()
                temporary.write("x", to: "README.md/child")
                let findings = Fleet.CI.Validation.Readme(family: .free).findings(in: temporary.subject)
                #expect(findings.map(\.rule) == ["README-read-failed"])
                #expect(findings.first?.message == "\(temporary.root)/README.md: could not be read")
            }

            @Test(
                arguments: [
                    ("[README-1]", "[README-1]"), ("[[MEM-12a]", "[MEM-12a]"), ("[SWIFT-TEST-3]", "[SWIFT-TEST-3]"),
                    ("[MEM-SAFE2-3]", "[MEM-SAFE2-3]"), ("[RFC-1] [CI-2]", "[CI-2]"), ("[SWIFT-1]", nil), ("[README]", nil),
                    ("[README-]", nil), ("[README-a]", nil), ("[README-1ab]", nil), ("[README-1A]", nil), ("[README--1]", nil),
                    ("[README-2B-1]", nil), ("[README-x-1]", nil), ("[README-A.B-1]", nil), ("[README-1", nil),
                    ("README-1]", nil), ("[12]", nil), ("[README-1é]", nil), ("", nil),
                ] as [(String, String?)]
            )
            func `a citation is a known family, further words and a number between brackets`(_ text: String, _ citation: String?) {
                #expect(Fleet.CI.Validation.Readme.citation(in: text) == citation)
            }

            @Test(
                arguments: [
                    ("> **Status: Archived**", "Archived"), (">**Status:Gone soon **", "Gone soon"), ("a > b\n>  **Status: X** > **Status: Y**", "X"),
                    ("> **Status: **", ""), ("> x**Status: X**", nil), ("> **Status:**", nil), ("> **Status: X*", nil), ("**Status: X**", nil),
                    ("> Status: X", nil), ("> **Status: X", nil), ("> **Status: a*b** > **Status: Z**", "Z"),
                ] as [(String, String?)]
            )
            func `a status is the bold text of a quote`(_ text: String, _ status: String?) {
                #expect(Fleet.CI.Validation.Readme.status(in: text) == status)
            }

            @Test func `a root that is no path is unreadable, not an absent readme`() throws {
                let subject = Fleet.CI.Validation.Subject(repository: .init(owner: "a", name: "b"), root: "/a\0b")
                #expect(Fleet.CI.Validation.Readme(family: .placeholder).findings(in: subject).map(\.rule) == ["README-read-failed"])
            }

            @Test func `the folder of a file is the text before its last slash`() {
                #expect(["/usr/bin/git", "bin/git", "/git", "git", ""].map(\.directoryPortion) == ["/usr/bin", "bin", "", "", ""])
            }

            @Test func `code blocks go, and one that never ends stays as text`() {
                typealias Readme = Fleet.CI.Validation.Readme
                #expect(Readme.strippingCodeBlocks("a```b```c```\nd```e") == "ace")
                #expect(Readme.strippingCodeBlocks("a```b```c```d") == "ac```d")
                #expect(Readme.strippingCodeBlocks("a") == "a")
            }

            @Test func `lines end at each kind of line end, and the last one needs none`() {
                #expect(Fleet.CI.Validation.Readme.splitLines("a\nb\r\nc\rd") == ["a", "b", "c", "d"])
                #expect(Fleet.CI.Validation.Readme.splitLines("a\n\nb\n") == ["a", "", "b"])
                #expect(Fleet.CI.Validation.Readme.splitLines("").isEmpty)
            }

            @Test func `a heading is one to six marks, a space and a text`() {
                #expect(["# a", "## a", "######\ta"].map(\.headingLevel) == [1, 2, 6])
                #expect(["a", "#a", "#", "# ", "####### a", " # a", ""].allSatisfy { $0.headingLevel == nil })
            }

            @Test func `a finding is one line of three fields`() {
                let finding = Fleet.CI.Validation.Finding(repository: .init(owner: "a", name: "b"), rule: "R-1", message: "x\ty\nz")
                #expect(finding.tsv == "a/b\tR-1\tx y z")
            }

            @Test func `a quoted text escapes what would end it`() {
                #expect(Fleet.CI.Validation.quoted("a\\b\nc\td\re") == #"'a\\b\nc\td\re'"#)
                #expect(Fleet.CI.Validation.quoted("it's") == #""it's""#)
                #expect(Fleet.CI.Validation.quoted(#"it's "b""#) == #"'it\'s "b"'"#)
            }
        }
    }
#endif
