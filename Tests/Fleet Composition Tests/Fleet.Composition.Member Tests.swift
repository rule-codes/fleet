#if Command
    import File_System
    import Fleet
    import Package_Manager
    import Package_Manager_Model
    import Testing

    @testable import Fleet_Composition

    @Suite struct `Fleet.Composition.Member Tests` {
        typealias Member = Fleet.Composition.Member

        @Test func `a checkout gives a member named for its folder, with the files and the manifest it holds`() throws {
            try Fixture.dumped { optics in
                #expect(optics.name == "optics")
                #expect(optics.entries.sorted() == ["Package.swift", "Sources"])
                #expect(optics.manifest.targets.map(\.name) == ["Lens"])
            }
        }

        @Test func `a checkout without a name, one that is not there and one SwiftPM cannot read are refused, each with its cause`() throws {
            try Fixture.folder(["optics/Package.swift": ""]) { root in
                let optics = File.Directory(File.Path("\(root)/optics"))
                #expect(throws: Fleet.Error.configuration("  has no name to give the package")) { try Member(checkout: File.Directory(File.Path(" "))) }
                #expect {
                    try Member(checkout: File.Directory(File.Path("\(root)/none")))
                } throws: {
                    "\($0)".contains("cannot list \(root)/none: ")
                }
                let failing = try Fixture.manager(answering: "echo 'no such target' >&2; exit 1", in: root)
                #expect(throws: Fleet.Error.process("cannot read the manifest of \(root)/optics:\nno such target\n")) { try Member(checkout: optics, manager: failing) }
                let silent = try Fixture.manager(answering: "exit 0", in: root)
                #expect {
                    try Member(checkout: optics, manager: silent)
                } throws: {
                    "\($0)".contains("cannot read the manifest of \(root)/optics: ")
                }
                #expect {
                    try Member(checkout: optics, manager: .init(executable: "\(root)/absent"))
                } throws: {
                    "\($0)".contains("cannot read the manifest of \(root)/optics: execution(")
                }
            }
        }

        @Test func `the folder of a target is the one its manifest names, else the first that is there, else the usual one`() throws {
            try Fixture.folder(["Source/Lens/a": "", "src/Lens/a": ""]) { root in
                let checkout = File.Directory(try File.Path(root))
                func folder(_ target: Package.Manifest.Target) -> Swift.String { Member.folder(of: target, at: checkout) }
                #expect(folder(.init(name: "Lens", kind: .regular)) == "Source/Lens")
                #expect(folder(.init(name: "Lens", kind: .regular, path: "src/Lens")) == "src/Lens")
                #expect(folder(.init(name: "Lens", kind: .regular, path: "Gone")) == "Gone")
                #expect(folder(.init(name: "Prism", kind: .regular)) == "Sources/Prism")
                #expect(folder(.init(name: "No\u{0}Path", kind: .regular)) == "Sources/No\u{0}Path")
            }
        }

        @Test func `the files counted are those of the targets' folders, and a folder that cannot be named holds none`() throws {
            try Fixture.folder(["Sources/A/a.swift": "", "Sources/A/Deep/b.swift": "", "Sources/A/c.txt": ""]) { root in
                let checkout = File.Directory(try File.Path(root))
                let manifest = Package.Manifest.Evaluation(
                    name: "p",
                    toolsVersion: Fixture.tools,
                    targets: [.init(name: "A", kind: .regular), .init(name: "No\u{0}Path", kind: .regular), .init(name: "Gone", kind: .regular)]
                )
                #expect(Member.files(in: manifest, at: checkout) == 2)
            }
        }

        @Test func `a main file makes a program only where the target builds it`() throws {
            try Fixture.folder(["Sources/A/Deep/main.c": "", "Sources/B/Old/main.swift": "", "Sources/C/domain.swift": "", "D": ""]) { root in
                let checkout = File.Directory(try File.Path(root))
                func holds(_ target: Package.Manifest.Target) -> Swift.Bool { Member.holdsMain(target, at: checkout) }
                #expect(holds(.init(name: "A", kind: .regular)))
                #expect(!holds(.init(name: "B", kind: .regular, exclude: ["Old/"])))
                #expect(!holds(.init(name: "B", kind: .regular, sources: ["New"])))
                #expect(holds(.init(name: "B", kind: .regular, sources: ["Old"])))
                #expect(!holds(.init(name: "C", kind: .regular)))
                #expect(!holds(.init(name: "D", kind: .regular, path: "D")))
                #expect(!holds(.init(name: "No\u{0}Path", kind: .regular)))
            }
        }

        @Test func `a member's dynamic libraries are in the order of their names`() throws {
            let member = try Fixture.member(
                "optics",
                at: "/checkouts/optics",
                .init(
                    name: "optics",
                    toolsVersion: Fixture.tools,
                    products: ["B", "A"].map { .init(name: .init(_unchecked: $0), kind: .library(.dynamic), targets: []) },
                    targets: [
                        .init(name: "Lens", kind: .regular, dependencies: [.target(name: "A"), .byName("B"), .product(name: "C", package: "c")])
                    ]
                )
            )
            #expect(member.libraries == ["A", "B"])
            #expect(member.manifest.targets.map(Member.local) == [["A", "B"]])
        }

        @Test func `a member taken without its pins links all it holds, its manifest too`() throws {
            try Fixture.folder(["optics/Package.swift": "a", "optics/Package.resolved": "b", "optics/README.md": "c"]) { root in
                let optics = try Fixture.member(
                    "optics",
                    at: "\(root)/optics",
                    entries: ["Package.swift", "Package.resolved", "README.md"],
                    .init(name: "optics", toolsVersion: Fixture.tools)
                )
                let copy = try optics.unpinned(at: File.Directory(File.Path("\(root)/copy")))
                #expect("\(copy.path)" == "\(root)/copy")
                #expect(try Fixture.text("\(root)/copy/Package.swift") == "a")
                #expect(try Fixture.text("\(root)/copy/README.md") == "c")
                #expect(try !Fixture.exists("\(root)/copy/Package.resolved"))
            }
        }
    }
#endif
