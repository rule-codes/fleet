#if Command
    import File_System
    import Fleet
    import Fleet_Composition
    import Fleet_Fork

    extension Fleet.Application.Fork.Eval {
        struct Sides: Sendable {
            let work: Swift.String
            let original: Swift.String
            let fork: Swift.String
            var swaps: [Fleet::Fleet.Fork.Eval.Swap] = []
            var inventory = Fleet::Fleet.Inventory(rows: [])

            init(work: Swift.String, name: Swift.String) {
                self.work = work
                original = "\(work)/original/\(name)"
                fork = "\(work)/fork/\(name)"
            }
        }
    }

    extension Fleet.Application.Fork.Eval.Sides {
        func take(
            _ checkout: Swift.String,
            at revision: Swift.String,
            beside upstream: Swift.String,
            at baseline: Swift.String
        ) async throws(Fleet::Fleet.Error) -> Swift.String {
            try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                Fleet.Application.Sweep.remove(fork)
                try Fleet.Application.Fork.fetch(upstream, commit: baseline, to: original)
            }
            try await Self.git(["clone", "--quiet", checkout, fork])
            try await Self.git(["-C", fork, "checkout", "--quiet", revision, "--"])
            let head = try await Self.git(["-C", fork, "rev-parse", "HEAD"])
            return Swift.String(head.prefix { !$0.isWhitespace })
        }

        @discardableResult
        private static func git(_ arguments: [Swift.String]) async throws(Fleet::Fleet.Error) -> Swift.String {
            let result = try await Fleet.Application.Sweep.Lint.run(["git"] + arguments)
            guard result.code == 0 else { throw .repository("git \(arguments.joined(separator: " ")) failed: \(result.err)") }
            return result.out
        }

        static func products(of package: Swift.String, _ counter: Fleet.Application.Fork.Eval.Counter) async throws(Fleet::Fleet.Error) -> Swift.String {
            let shown = try await counter.run(["swift", "build", "-c", "release", "--show-bin-path"], in: package)
            guard let line = shown.split(separator: "\n").first(where: { $0.hasPrefix("/") }) else { throw .process("swift build names no folder of products") }
            return Swift.String(line)
        }
    }
#endif
