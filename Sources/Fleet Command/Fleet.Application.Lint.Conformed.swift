#if Command
    import File_System
    import Git
    import Git_Client
    import Fleet
    import Fleet_Counted
    import Fleet_Source

    extension Fleet.Application.Lint {
        struct Conformed: Sendable, Equatable {
            var failing: [Swift.String] = []
            var notes: [Swift.String] = []
        }
    }

    extension Fleet.Application.Lint.Conformed {
        typealias Asking = @Sendable (_ root: Swift.String, _ files: [Swift.String]) async throws(Fleet::Fleet.Error) -> Swift.String

        static var subject: Swift.String { "rule codes lint: conformances" }

        static var none: Swift.String { "no-reasons.json" }

        static var limit: Swift.Duration { .seconds(120) }

        static func measure(at root: File.Path, git: Git.Client, asking: Asking) async -> Self {
            do throws(Fleet::Fleet.Error) {
                return try await judged(at: root, git: git, asking: asking)
            } catch {
                return Self(notes: ["\(subject): the types of the changed files were not judged: \(error)"])
            }
        }

        private static func judged(at given: File.Path, git: Git.Client, asking: Asking) async throws(Fleet::Fleet.Error) -> Self {
            let root = try Fleet.Application.Compose.canonical(given)
            let comparison = try Fleet.Application.Lint.Comparison(at: root, git: git)
            let manifest = Fleet::Fleet.Counted.Manifest(
                try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(root)/Package.swift"))
            )
            let folders = manifest.libraries.map { "\($0.path)/" }
            func held(_ files: [Swift.String]) -> [Swift.String] {
                files.filter { file in folders.contains { file.hasPrefix($0) } }
            }
            let files = held(comparison.files)
            guard !files.isEmpty else { return Self() }
            let findings = try Finding.all(in: try await asking("\(root)", files))
            guard !findings.isEmpty else { return Self() }
            let known: Swift.Set<Finding>
            do throws(Fleet::Fleet.Error) {
                let base = try Fleet.Application.Lint.Counted.Checkout(root: "\(root)").base(at: comparison.base, git: git)
                known = Swift.Set(try Finding.all(in: try await asking(base.root, files + held(comparison.deleted))))
            } catch {
                return Self(notes: findings.map(\.note) + ["\(subject): origin/main was not judged, so they pass: \(error)"])
            }
            return Self(
                failing: findings.filter { !known.contains($0) }.map(\.failure),
                notes: findings.filter(known.contains).map(\.note)
            )
        }

        static func asking(_ command: Swift.String?, in search: Swift.String?) -> Asking {
            { root, files async throws(Fleet::Fleet.Error) in
                let rule = "\(try Fleet::Fleet.Source.Application.Executable.path(of: command, in: search))"
                let end = Swift.ContinuousClock.now + limit
                let program = ["env", "-C", root, "CI=true", rule, "codes", "conformances", "--json"] + files.flatMap { ["--file", $0] }
                var ended = try await Fleet.Application.Sweep.step(program, until: end)
                let isUnread = ended.code == 2 && ended.err.contains(Fleet.Application.Reasons.Question.unread)
                if isUnread {
                    try Fleet.Application.Compose.make("\(root)/.build")
                    try Fleet.Application.Compose.write("[]\n", at: "\(root)/.build/\(none)")
                    ended = try await Fleet.Application.Sweep.step(program + ["--reasons", ".build/\(none)"], until: end)
                }
                guard !ended.late else {
                    throw .process("they took longer than \(limit.components.seconds) s; rule codes conformances judges them, and the sweep does")
                }
                guard ended.code < 2 else { throw .process(ended.err.split(separator: "\n").suffix(3).joined(separator: " ")) }
                return isUnread ? Self.unexcused(ended.out) : ended.out
            }
        }

        static func unexcused(_ answer: Swift.String) -> Swift.String {
            answer.split(separator: "\n").filter { !$0.contains(#""finding":"\#(Finding.excusable)""#) }.map { $0 + "\n" }.joined()
        }
    }
#endif
