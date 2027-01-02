#if Command
    import Package_Manager_Model
    import Fleet
    import Fleet_Composition
    import Fleet_Test_Support
    import Testing
    import Version

    @Suite(.instance)
    struct `Fleet.Composition.Taken Tests` {
        @Test
        func `every dependency of the text is read, also one a condition, a trait or the environment leaves out`() {
            let taken = Fleet.Composition.Taken.taken(
                in: """
                    var dependencies: [Package.Dependency] = [
                        .package(url: "https://github.com/a/from", from: "1.2.3"),
                        .package(url: "https://github.com/a/minor", .upToNextMinor(from: "0.1.0"), traits: ["X"]),
                        .package(url: "https://github.com/a/range", "1.0.0"..<"3.0.0"),
                        .package(url: "https://github.com/a/exact", exact: "2.0.0"),
                    ]
                    #if os(Windows)
                        dependencies.append(.package(url: "https://github.com/a/branch", branch: "main"))
                    #endif
                    if Context.environment["LOCAL"] != nil {
                        dependencies += [.package(path: "../local"), .package(name: "old", url: "https://github.com/a/old", .branch("dev"))]
                    }
                    let requirement: Package.Dependency.Requirement = .branch("main")
                    dependencies.append(.package(url: "https://github.com/a/named", requirement))
                    """
            )
            #expect(taken.map { $0.address.split(separator: "/").last.map(Swift.String.init) } == ["from", "minor", "range", "exact", "branch", "local", "old", "named"])
            #expect(taken.count { $0.isVersioned } == 4)
            #expect(taken.suffix(4).map(\.says) == [#"branch: "main""#, #"path: "../local""#, #"branch: "dev""#, "requirement"])
            #expect(taken[2].isMet(by: [Version.Semantic(major: 2, minor: 9, patch: 0)]))
            #expect(!taken[2].isMet(by: [Version.Semantic(major: 3, minor: 0, patch: 0)]))
            #expect(!taken[3].isMet(by: [Version.Semantic(major: 2, minor: 0, patch: 1)]))
        }

        typealias Taken = Fleet.Composition.Taken

        @Test(arguments: [
            (#".package(path: folder)"#, "folder", "path: folder"), (#".package(name: "a")"#, #".package(name: "a")"#, "no url, id or path"),
            (#".package(id: "m.l", exact: "1.0.0")"#, "m.l", #"exact: "1.0.0""#), (#".package(url: base + "/a", branch: "b")"#, #"base + "/a""#, #"branch: "b""#),
            (#".package(url: "a")"#, "a", "no version"), (#".package(url: "a", branch: name)"#, "a", "branch: name"),
            (#".package(url: "a", exact: "one")"#, "a", #"exact: "one""#), (#".package(url: "a", since: "1.0.0")"#, "a", #"since: "1.0.0""#),
            (#".package(url: "a", revision: "0123abcd00000000000000000000000000000000")"#, "a", #"revision: "0123abcd00000000000000000000000000000000""#),
            (#".package(url: "a", .upToNextMajor(from: "1.0.0"))"#, "a", #"from: "1.0.0""#), (#".package(url: "a", "1.0.0"..."2.0.0")"#, "a", #""1.0.0"..."2.0.0""#),
        ])
        func `each form of a dependency gives its address and what it says`(call: Swift.String, address: Swift.String, says: Swift.String) {
            #expect(Taken.taken(in: "let a: D = \(call)").map { [$0.address, $0.says] } == [[address, says]])
        }

        @Test(arguments: [#""1.0.0" + "2.0.0""#, #""1.0.0"..<"2""#, #""1"..<"2.0.0""#, "low..<high", #"a..<b..<c"#])
        func `a value that is no range of versions gives no requirement`(_ value: Swift.String) {
            let taken = Taken.taken(in: ".package(url: \"a\", \(value))")
            #expect(taken.map(\.requirement) == [nil])
            #expect(taken.map(\.says) == [value])
        }

        @Test func `what SwiftPM reads of a manifest gives the address of each dependency, and a lower bound as the range it stands for`() throws {
            try Fixture.dumped { optics in
                let taken = optics.manifest.dependencies.map(Taken.init)
                #expect(taken.map(\.address) == ["https://github.com/rule-codes/Prisms.git", "https://github.com/apple/swift-nio", "/mirror", "/checkouts/lenses", "mona.link"])
                #expect(taken.map(\.says) == [#"branch: "main""#, #""2.0.0"..<"3.0.0""#, #"path: "/mirror""#, #"path: "/checkouts/lenses""#, #"exact: "1.0.0""#])
                #expect(taken.map(\.isVersioned) == [false, true, false, false, true])
            }
        }

        static let (one, two) = (Version.Semantic(major: 1, minor: 0, patch: 0), Version.Semantic(major: 2, minor: 0, patch: 0))

        @Test func `each requirement is said as a manifest writes it`() {
            #expect(Taken.says(.upToNextMajor(from: Self.one)) == #"from: "1.0.0""#)
            #expect(Taken.says(.range(.init(lower: .inclusive(Self.one), upper: .exclusive(Self.two)))) == #""1.0.0"..<"2.0.0""#)
            #expect(Taken.says(.range(.init(lower: .exclusive(Self.one), upper: .inclusive(Self.two)))) == #""1.0.0"..."2.0.0""#)
            #expect(Taken.says(.range(.init(lower: .inclusive(Self.one), upper: .unbounded))) == #""1.0.0"..."#)
            #expect(Taken.says(.range(.init(lower: .unbounded, upper: .exclusive(Self.two)))) == #"..<"2.0.0""#)
        }

        @Test func `a branch, a commit and no requirement are met by no version, and a version by its own`() {
            let taken = Taken.taken(in: #".package(url: "a", branch: "b"); .package(url: "a", from: "1.0.0"); .package(path: "p")"#)
            #expect(taken.map { $0.isMet(by: [Self.one]) } == [false, true, false])
            #expect(taken.map { $0.isMet(by: [Self.two]) } == [false, false, false])
        }
    }
#endif
