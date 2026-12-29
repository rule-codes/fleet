#if Command
    import File_System
    import Process
    import Fleet
    import Fleet_Composition
    import Standard_Library_Extensions_Test_Support
    import Synchronization
    import Testing
    import Thread

    @testable import Fleet_Command

    extension Fleet.CI.Command.Source.Baseline {
        @Suite struct Test {
            typealias Baseline = Fleet.CI.Command.Source.Baseline

            static func temporary() throws -> File.Directory {
                let anchor = try File.Path.Temporary.deterministic(prefix: "rule-baseline-tests", key: "", suffix: "")
                return File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-baseline-tests-"))
            }

            static func git(_ arguments: [Swift.String]) throws -> Swift.String {
                let identity = ["-c", "user.name=rule", "-c", "user.email=rule@example.com", "-c", "commit.gpgsign=false"]
                let output = try Process.Spawn.run(
                    .init(executable: "/usr/bin/env", arguments: ["git"] + identity + arguments, stdout: .pipe, stderr: .pipe)
                )
                guard case .exited(0) = output.status else {
                    throw Fleet.Error.filesystem(Swift.String(decoding: output.stderr ?? [], as: Swift.UTF8.self))
                }
                return Swift.String(decoding: output.stdout ?? [], as: Swift.UTF8.self).split(separator: "\n").first.map(Swift.String.init) ?? ""
            }

            final class Hold: Swift.Sendable {
                let released = Atomic<Swift.Bool>(false)
            }

            @Test(.hang)
            func `the baseline is read while other work holds every thread of the shared pool`() async throws {
                let directory = try Self.temporary()
                defer { try? directory.delete.recursive() }
                let remote = "\(directory.path)/remote"
                _ = try Self.git(["init", "--quiet", remote])
                _ = try Self.git(["-C", remote, "commit", "--quiet", "--allow-empty", "-m", "first"])
                let first = try Self.git(["-C", remote, "rev-parse", "HEAD"])

                let hold = Hold()
                defer { hold.released.store(true, ordering: .releasing) }
                let workers = Swift.Int(clamping: Thread::Thread.Executor.Sharded.Options().count.underlying)
                let (started, start) = AsyncStream.makeStream(of: Swift.Void.self)
                let holders = (0..<(workers * 4)).map { _ in
                    Task {
                        try await Thread::Thread.Pool.shared.run { () throws(Fleet.Error) in
                            start.yield()
                            while !hold.released.load(ordering: .acquiring) {
                                do throws(Process.Error) {
                                    _ = try Process.Spawn.run(.init(executable: "/usr/bin/env", arguments: ["sleep", "0.05"]))
                                } catch {
                                    throw .process("cannot run sleep: \(error)")
                                }
                            }
                        }
                    }
                }
                var occupied = started.makeAsyncIterator()
                for _ in 0..<workers { await occupied.next() }

                let baseline = try await withTaskCancellationHandler {
                    try await Baseline.revision(for: first, of: .init(owner: "rule-codes", name: "example"), from: remote, pause: .zero)
                } onCancel: {
                    hold.released.store(true, ordering: .releasing)
                }
                hold.released.store(true, ordering: .releasing)
                for holder in holders { try await holder.value }

                #expect(baseline == nil)
            }

            @Test func `git names the parent of a commit, and none for the first commit`() throws {
                let directory = try Self.temporary()
                defer { try? directory.delete.recursive() }
                let remote = "\(directory.path)/remote"
                _ = try Self.git(["init", "--quiet", remote])
                _ = try Self.git(["-C", remote, "commit", "--quiet", "--allow-empty", "-m", "first"])
                let first = try Self.git(["-C", remote, "rev-parse", "HEAD"])
                _ = try Self.git(["-C", remote, "commit", "--quiet", "--allow-empty", "-m", "second\n\nparent 0123456789abcdef0123456789abcdef01234567"])
                let second = try Self.git(["-C", remote, "rev-parse", "HEAD"])
                #expect(try Baseline.parents(of: second, from: remote, at: "\(directory.path)/second") == [first])
                #expect(try Baseline.parents(of: first, from: remote, at: "\(directory.path)/first") == [])
            }

            @Test(.hang) func `a remote that refuses the connection is tried again and then unmeasured`() async {
                let error = await #expect(throws: Fleet.Error.self) {
                    _ = try await Baseline.revision(
                        for: "0123456789abcdef0123456789abcdef01234567",
                        of: .init(owner: "rule-codes", name: "example"),
                        from: "http://127.0.0.1:9/example.git",
                        pause: .zero
                    )
                }
                guard case .unmeasured = error else {
                    Issue.record("\(error.map { "\($0)" } ?? "no error") is not unmeasured")
                    return
                }
                #expect("\(error.map { "\($0)" } ?? "")".contains("(\(Fleet.Inventory.attempts) attempts)"))
            }

            @Test(.hang) func `a remote that answers is read, and a first commit has no baseline`() async throws {
                let directory = try Self.temporary()
                defer { try? directory.delete.recursive() }
                let remote = "\(directory.path)/remote"
                _ = try Self.git(["init", "--quiet", remote])
                _ = try Self.git(["-C", remote, "commit", "--quiet", "--allow-empty", "-m", "first"])
                let first = try Self.git(["-C", remote, "rev-parse", "HEAD"])
                let baseline = try await Baseline.revision(
                    for: first,
                    of: .init(owner: "rule-codes", name: "example"),
                    from: remote,
                    pause: .zero
                )
                #expect(baseline == nil)
            }

            @Test(.hang, arguments: [(root: 8, leaf: 50), (root: 8, leaf: 2)])
            func `a nested package is held to its own count at the first parent, and the root to the root's`(root: Swift.Int, leaf: Swift.Int) async throws {
                let directory = try Self.temporary()
                defer { try? directory.delete.recursive() }
                let remote = "\(directory.path)/remote"
                try Fleet.Application.Compose.make("\(remote)/server/leaf")
                for (folder, count) in ["": root, "/server/leaf": leaf] {
                    try Fleet.Application.Compose.write("// a manifest\n", at: "\(remote)\(folder)/Package.swift")
                    try Fleet.Application.Compose.write("\(count)", at: "\(remote)\(folder)/count")
                }
                _ = try Self.git(["init", "--quiet", remote])
                _ = try Self.git(["-C", remote, "add", "."])
                _ = try Self.git(["-C", remote, "commit", "--quiet", "-m", "first"])
                let first = try Self.git(["-C", remote, "rev-parse", "HEAD"])
                _ = try Self.git(["-C", remote, "commit", "--quiet", "--allow-empty", "-m", "second"])
                let second = try Self.git(["-C", remote, "rev-parse", "HEAD"])

                func compared(_ folder: Swift.String, _ count: Swift.Int) async throws -> (failing: [Swift.String], notes: [Swift.String]) {
                    try await Baseline.overruns(
                        repository: .init(owner: "rule-codes", name: "example"),
                        folder: folder,
                        revision: second,
                        head: "",
                        counts: ["raw concept": count],
                        measurer: "m",
                        tools: File.Directory(try Fleet.Application.Compose.path("\(directory.path)/tools")),
                        from: remote,
                        measuring: { package, _ throws(Fleet.Error) in
                            ["raw concept": Swift.Int(try Fleet.Composition.text(at: Fleet.Application.Compose.path("\(package)/count"))) ?? -1]
                        }
                    )
                }
                for _ in 0..<2 {
                    for (folder, limit) in [("", root), ("server/leaf", leaf)] {
                        let name = folder.isEmpty ? "rule-codes/example" : "rule-codes/example/server/leaf"
                        #expect(try await compared(folder, limit).failing.isEmpty)
                        let over = try await compared(folder, limit + 1).failing
                        #expect(over == ["ratchet: \(name) has \(limit + 1) `raw concept` findings, \(limit) at \(first.prefix(7)). A rule's count doesn't rise."])
                    }
                }
                let absent = try await compared("elsewhere", 1)
                #expect(absent.failing.isEmpty && absent.notes.first?.contains("rule-codes/example/elsewhere could not be measured") == true)
            }

            @Test func `an unreachable remote is told from one that answered`() {
                #expect(Baseline.unreachable("fatal: unable to access 'https://github.com/a/b.git/': Could not resolve host"))
                #expect(Baseline.unreachable("fatal: unable to access 'x': The requested URL returned error: 503"))
                #expect(!Baseline.unreachable("fatal: remote error: upload-pack: not our ref 0123456"))
            }

            @Test func `a repository's address is its place at GitHub`() {
                #expect(Baseline.address(of: .init(owner: "rule-codes", name: "example")) == "https://github.com/rule-codes/example.git")
            }

            @Test(.hang) func `a baseline reads the dependency checkouts of the head, so that a finding counts the same at both`() throws {
                let directory = try Self.temporary()
                defer { try? directory.delete.recursive() }
                let base = "\(directory.path)"
                let head = "\(base)/head"
                _ = try Self.git(["init", "--quiet", head])
                for place in ["\(head)/.build/checkouts/resolved", "\(base)/sibling", "\(base)/plain"] {
                    _ = try Self.git(["init", "--quiet", place])
                }
                for place in ["\(head)/.build/checkouts/resolved", "\(base)/sibling"] {
                    _ = try Self.git(["-C", place, "commit", "--quiet", "--allow-empty", "-m", "manifest"])
                    _ = try Process.Spawn.run(.init(executable: "/usr/bin/env", arguments: ["touch", "\(place)/Package.swift"], stdout: .pipe, stderr: .pipe))
                }
                let baseline = "\(base)/baseline"
                _ = try Self.git(["init", "--quiet", baseline])
                try Baseline.link(dependenciesOf: head, into: baseline)
                let checkouts = "\(baseline)/.build/checkouts"
                #expect(Swift.Set(try Fleet.Application.Sweep.Graph.entries(of: checkouts)) == ["resolved", "sibling"])
                try Baseline.link(dependenciesOf: "", into: "\(base)/none")
                #expect(throws: Fleet.Error.self) { _ = try Fleet.Application.Sweep.Graph.entries(of: "\(base)/none/.build/checkouts") }
            }
        }
    }
#endif
