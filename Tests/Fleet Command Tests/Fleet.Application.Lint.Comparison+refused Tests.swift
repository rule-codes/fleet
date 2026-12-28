#if Command && !os(Windows)
    import File_System
    import Git
    import Git_Client
    import Fleet
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Lint.Comparison.Test {
        @Suite(.timeLimit(.minutes(5))) struct `Refused Test` {
            typealias Comparison = Fleet.Application.Lint.Comparison
            typealias Fixture = Fleet.Application.Lint.Comparison.Test.Fixture

            static func said(_ body: () throws(Fleet.Error) -> Swift.Void) -> Swift.String {
                do throws(Fleet.Error) { try body() } catch { return "\(error)" }
                return ""
            }

            static func git(_ fixture: Fixture, failing verb: Swift.String) throws -> Git.Client {
                let script = "#!/bin/sh\ncase \"$*\" in *\(verb)*) echo refused >&2; exit 1;; esac\nexec '\(Git.Client.installed)' \"$@\"\n"
                let folder = File.Path("\(fixture.root.path)")
                try Fixture.write(script, to: "git", in: folder)
                try File.System.Metadata.Permissions.set(.executable, at: File.Path("\(folder)/git"))
                return Git.Client(executable: "\(folder)/git")
            }

            @Test
            func `a history that shares nothing with origin/main says so, and a shallow clone how to end it`() throws {
                let fixture = try Fixture()
                defer { try? fixture.root.delete.recursive() }
                let checkout = fixture.checkout
                try Fixture.run(["checkout", "--quiet", "--orphan", "other"], at: checkout)
                try Fixture.commit("other", at: checkout)
                let left = "UNMEASURED: cannot find where the Git checkout at \(try Fleet.Application.Compose.canonical(checkout)) left origin/main: "
                #expect(Self.said { () throws(Fleet.Error) in _ = try Comparison(at: checkout, git: Git.Client()) } == left + "they share no history")
                try Fixture.run(["fetch", "--quiet", "--depth", "1", "file://\(fixture.upstream)", "main"], at: checkout)
                let shallow = Self.said { () throws(Fleet.Error) in _ = try Comparison(at: checkout, git: Git.Client()) }
                #expect(shallow == left + "the clone is shallow and does not reach that point; run `git fetch --unshallow origin`")
            }

            @Test(arguments: [
                ("merge-base", "cannot find where the Git checkout at "), ("ls-files", "cannot compare the Git checkout at "),
                ("cat-file", "cannot read the changed files as they were at "),
            ])
            func `what Git refuses is unmeasured, with what was asked of it`(verb: Swift.String, said: Swift.String) throws {
                let fixture = try Fixture()
                defer { try? fixture.root.delete.recursive() }
                let git = try Self.git(fixture, failing: verb)
                let error = Self.said { () throws(Fleet.Error) in
                    let comparison = try Comparison(at: fixture.checkout, git: git)
                    _ = try Comparison.contents(of: ["Kept.swift"], at: comparison.base, prefix: "", in: fixture.checkout, git: git)
                }
                #expect(error.hasPrefix("UNMEASURED: \(said)"), "\(error)")
            }

            @Test
            func `a file is read as it was at the commit, by its path in the package`() throws {
                let fixture = try Fixture()
                defer { try? fixture.root.delete.recursive() }
                try Fixture.write("let inner = 2\n", to: "Nested/Inner.swift", in: fixture.checkout)
                let read = try Comparison.contents(of: ["Inner.swift", "New.swift"], at: fixture.base, prefix: "Nested/", in: fixture.checkout, git: Git.Client())
                #expect(read == ["Inner.swift": Swift.Array("let inner = 1\n".utf8)])
            }

            @Test
            func `only the deleted Swift files of the package are named, by their path in it`() throws {
                let fixture = try Fixture()
                defer { try? fixture.root.delete.recursive() }
                for name in ["Kept.md", "Nested/Inner.md", "Nested/Other.swift"] { try Fixture.write("x\n", to: name, in: fixture.upstream) }
                try Fixture.commit("more", at: fixture.upstream)
                try Fixture.run(["pull", "--quiet"], at: fixture.checkout)
                try Fixture.run(["rm", "--quiet", "Gone.swift", "Kept.md", "Nested/Inner.md", "Nested/Inner.swift"], at: fixture.checkout)
                try Fixture.write("y\n", to: "Nested/Other.swift", in: fixture.checkout)
                let nested = try Comparison(at: File.Path("\(fixture.checkout)/Nested"), git: Git.Client())
                #expect(nested.deleted == ["Inner.swift"])
                #expect(nested.files == ["Other.swift"])
            }

            @Test
            func `the line of an empty selection counts each kind of error, and exits 1 for either`() throws {
                let fixture = try Fixture()
                defer { try? fixture.root.delete.recursive() }
                let comparison = try Comparison(at: fixture.checkout, git: Git.Client())
                #expect(comparison.empty(subject: "s").hasSuffix("; nothing was linted (exit 0)"))
                #expect(comparison.empty(subject: "s", messages: 2).hasSuffix("; nothing was linted 2 errors in commit messages (exit 1)"))
                #expect(comparison.empty(subject: "s", counts: 1).hasSuffix("; nothing was linted 1 errors in hand-written counts (exit 1)"))
                #expect(comparison.empty(subject: "s", messages: 1, counts: 1).hasSuffix("1 errors in commit messages, 1 errors in hand-written counts (exit 1)"))
            }

            @Test
            func `a file that was dirty before the repair, or is new, is not named as changed by it`() throws {
                let fixture = try Fixture()
                defer { try? fixture.root.delete.recursive() }
                let git = Git.Client()
                try Fixture.write("let kept = 2\n", to: "Kept.swift", in: fixture.checkout)
                let before = try git.status(at: fixture.checkout)
                try Fixture.write("let inner = 2\n", to: "Nested/Inner.swift", in: fixture.checkout)
                try Fixture.write("let gone = 2\n", to: "Gone.swift", in: fixture.checkout)
                try Fixture.write("let new = 2\n", to: "New.swift", in: fixture.checkout)
                let lines = Comparison.pending(try git.status(at: fixture.checkout), before: before, package: "Nested/")
                #expect(lines.map { $0.split(separator: " ")[3] } == ["Gone.swift", "Inner.swift"])
            }
        }
    }
#endif
