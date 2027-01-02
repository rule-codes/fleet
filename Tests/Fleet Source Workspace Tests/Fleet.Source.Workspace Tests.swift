#if Command
    import File_System
    import Fleet
    import Git
    import Git_Client
    import Lint_Check
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Source_Workspace

    @Suite(.instance) struct `Fleet.Source.Workspace Tests` {
        typealias Workspace = Fleet.Source.Workspace

        static let example = ["Package.swift": "// swift-tools-version: 6.4\n", "Sources/Example.swift": "public enum Example {}\n"]

        static func subject(_ folder: Folder, _ paths: [Swift.String], of identity: Swift.String = "rule-codes/example") throws(Fleet.Error) -> Lint.Check.Subject {
            try Workspace.subject(identity: identity, root: File.Directory(try Workspace.path(folder.path)), paths: paths)
        }

        static func message(_ body: () throws(Fleet.Error) -> Swift.Void) -> Swift.String {
            do throws(Fleet.Error) {
                try body()
                return "no error"
            } catch {
                return "\(error)"
            }
        }

        @Test func `a subject binds the exact clean revision, and refuses another one or a change beside it`() throws {
            let folder = try Folder(Self.example)
            try folder.commit()
            let head = try Git.Client().head(at: try File.Path(folder.path))
            let slug = Fleet.Repository.Slug(owner: "rule-codes", name: "example")
            #expect(try Workspace.subject(repository: slug, revision: head, root: folder.path).identity == "rule-codes/example@\(head)")

            let other = try Git.Object.ID(Swift.String(repeating: "0", count: 40))
            let refused = Self.message { () throws(Fleet.Error) in _ = try Workspace.subject(repository: slug, revision: other, root: folder.path) }
            #expect(refused.contains("source package HEAD is \(head), expected \(other)"))
            try folder.write("// changed\n", to: "Package.swift")
            let changed = Self.message { () throws(Fleet.Error) in _ = try Workspace.subject(repository: slug, revision: head, root: folder.path) }
            #expect(changed.contains("source package has changes outside revision \(head)"))
        }

        @Test func `a folder that is no checkout is named with its repository, and with its identity`() throws {
            let folder = try Folder(Self.example)
            let slug = Fleet.Repository.Slug(owner: "rule-codes", name: "example")
            let zero = try Git.Object.ID(Swift.String(repeating: "0", count: 40))
            let bound = Self.message { () throws(Fleet.Error) in _ = try Workspace.subject(repository: slug, revision: zero, root: folder.path) }
            #expect(bound.contains("cannot bind source package rule-codes/example: "))
            let listed = Self.message { () throws(Fleet.Error) in _ = try Workspace.subject(identity: "working tree", root: folder.path) }
            #expect(listed.contains("cannot enumerate Git paths for working tree: "))
        }

        @Test func `a working tree leaves out a tracked file that was removed, and keeps a link for the check of links`() throws {
            let folder = try Folder(Self.example)
            try folder.link("Sources/Linked.swift", to: "Example.swift")
            try folder.commit()
            let refused = Self.message { () throws(Fleet.Error) in _ = try Workspace.subject(identity: "working tree", root: folder.path) }
            #expect(refused.contains("source artifact is missing or not a regular file: Sources/Linked.swift"))
            try folder.remove("Sources/Linked.swift")
            try folder.remove("Sources/Example.swift")
            #expect(try Workspace.subject(identity: "working tree", root: folder.path).artifacts.map(\.path) == ["Package.swift"])
        }

        @Test func `a fork leaves out its upstream's Tests and links, and a library neither`() throws {
            let folder = try Folder(Self.example)
            try folder.write("import XCTest\n", to: "Tests/ExampleTests/ExampleTests.swift")
            let paths = ["Package.swift", "Sources/Example.swift", "Tests/ExampleTests/ExampleTests.swift"]
            #expect(try Self.subject(folder, paths, of: "rule-forks/example@HEAD").artifacts.map(\.path) == ["Package.swift", "Sources/Example.swift"])
            #expect(try Self.subject(folder, paths, of: "rule-codes/example@HEAD").artifacts.map(\.path.description) == paths)
            try folder.link("Sources/Linked.swift", to: "Example.swift")
            let linked = ["Package.swift", "Sources/Example.swift", "Sources/Linked.swift"]
            #expect(try Self.subject(folder, linked, of: "rule-forks/example@HEAD").artifacts.map(\.path) == ["Package.swift", "Sources/Example.swift"])
            #expect(throws: Fleet.Error.self) { try Self.subject(folder, linked) }
        }

        @Test func `every Swift file that Git names is of the subject, with the digest of what it holds`() throws {
            let folder = try Folder(Self.example)
            try folder.write("abc", to: "Tests/Unit/A Tests.swift")
            try folder.write("enum Residue {}\n", to: ".workspace/Residue.swift")
            let subject = try Self.subject(folder, ["Package.swift", "README.md", "Sources/Example.swift", "Tests/Unit/A Tests.swift"])
            #expect(subject.paths(of: .swift) == ["Package.swift", "Sources/Example.swift", "Tests/Unit/A Tests.swift"])
            #expect(subject.artifacts.last?.digest == .init("ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"))
            #expect(subject.root == folder.path)
        }

        @Test func `a package without a manifest, or a path that leaves it, is refused`() throws {
            let empty = try Folder(["Sources/Example.swift": ""])
            #expect(Self.message { () throws(Fleet.Error) in _ = try Self.subject(empty, []) }.contains("source member manifest is missing at \(empty.path)"))
            let folder = try Folder(Self.example)
            #expect(Self.message { () throws(Fleet.Error) in _ = try Self.subject(folder, ["../A.swift"]) }.contains("invalid source artifact path ../A.swift"))
            #expect(Self.message { () throws(Fleet.Error) in _ = try Self.subject(folder, ["Sources/Gone.swift"]) }.contains("not a regular file: Sources/Gone.swift"))
        }

        @Test func `a file reached through a linked folder is refused outside the package, and a second time inside it`() throws {
            let outside = try Folder(["A.swift": "enum A {}\n"])
            let folder = try Folder(Self.example)
            try folder.link("Outside", to: outside.path)
            try folder.link("Again", to: "Sources")
            let left = Self.message { () throws(Fleet.Error) in _ = try Self.subject(folder, ["Outside/A.swift"]) }
            #expect(left.contains("source artifact escapes workspace member: Outside/A.swift"))
            let twice = Self.message { () throws(Fleet.Error) in _ = try Self.subject(folder, ["Again/Example.swift", "Sources/Example.swift"]) }
            #expect(twice.contains("duplicate canonical source artifact: Sources/Example.swift"))
        }

        @Test func `a declared control that the paths do not hold is refused, unless there are no paths`() throws {
            let folder = try Folder(Self.example)
            let missing = Self.message { () throws(Fleet.Error) in _ = try Self.subject(folder, ["Package.swift"], of: "rule-codes/cursor") }
            #expect(missing.contains("declared negative control is not a source artifact: "))
            #expect(try Self.subject(folder, [], of: "rule-codes/cursor").artifacts.map(\.path) == ["Package.swift"])
        }

        @Test func `what is no path, does not exist or cannot be read says so`() throws {
            let folder = try Folder()
            #expect(Self.message { () throws(Fleet.Error) in _ = try Workspace.path("a\0b") }.contains(" is not a path: "))
            let gone = File.Path("\(folder.path)/gone")
            #expect(Self.message { () throws(Fleet.Error) in _ = try Workspace.canonical(gone) }.contains("cannot canonicalize \(gone): "))
            #expect(Self.message { () throws(Fleet.Error) in _ = try Workspace.bytes(of: File(gone)) }.contains("cannot read source artifact "))
        }
    }
#endif
