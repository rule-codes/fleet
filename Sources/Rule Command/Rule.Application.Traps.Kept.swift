#if Command
    import Async_Fanout
    import Cardinal
    import File_System
    import Rule

    extension Rule.Application.Traps {
        struct Kept {
            let directory: Swift.String
        }
    }

    extension Rule.Application.Traps.Kept {
        typealias Invocation = Rule.Application.Traps.Invocation
        typealias Log = Rule.Application.Traps.Log

        private var log: Swift.String { "\(directory)/calls.log" }

        private var toolchain: Swift.String { "\(directory)/toolchain" }

        private func tree(_ module: Swift.String) -> Swift.String { "\(directory)/trees/\(module).json" }

        private func call(_ module: Swift.String) -> Swift.String { "\(directory)/trees/\(module).call" }

        private static func text(_ file: Swift.String) throws(Rule::Rule.Error) -> Swift.String? {
            let path = try Rule.Application.Compose.path(file)
            guard File.System.Stat.exists(at: path) else { return nil }
            return try Rule.Application.Rename.text(at: path)
        }

        func invocations() throws(Rule::Rule.Error) -> [Invocation] {
            let invocations = Log(try Rule.Application.Rename.text(at: Rule.Application.Compose.path(log))).invocations
            guard !invocations.isEmpty else { throw .unmeasured("the build printed no call of the compiler") }
            return invocations
        }

        func build(_ root: Swift.String) async throws(Rule::Rule.Error) {
            let version = try await Rule.Application.Sweep.Lint.run(["swift", "--version"]).out
            var kept = Log()
            if try Self.text(toolchain) == version, let text = try Self.text(log) { kept = Log(text) }
            if !kept.isWhole {
                kept = Log()
                for folder in ["out", "debug", "trees"] { Rule.Application.Sweep.remove("\(directory)/\(folder)") }
            }
            Rule.Application.Sweep.remove(toolchain)
            let built = try await Rule.Application.Sweep.Lint.run([
                "swift", "build", "--package-path", root, "--scratch-path", directory, "--enable-all-traits", "-v",
            ])
            let ending = Rule.Application.Break.Ending(code: built.code, output: built.out + built.err)
            if ending.isKilled { throw .unmeasured("\(ending.said):\n\(Rule.Application.Break.Trial.tail(built.out + built.err))") }
            try keep(Log(built.out + "\n" + built.err), onto: kept, of: version)
            guard built.code == 0 else {
                throw .unmeasured("the package does not build:\n\(Rule.Application.Break.Trial.tail(built.out + built.err))")
            }
        }

        private func keep(_ new: Log, onto kept: Log, of version: Swift.String) throws(Rule::Rule.Error) {
            try Rule.Application.Compose.make("\(directory)/trees")
            let merged = new.merged(onto: kept)
            for call in new.calls { Rule.Application.Sweep.remove(self.call(call.invocation.module)) }
            let left = Swift.Set(merged.calls.map(\.invocation.module))
            for module in Swift.Set(kept.calls.map(\.invocation.module)).subtracting(left) {
                Rule.Application.Sweep.remove(call(module))
                Rule.Application.Sweep.remove(tree(module))
            }
            try Rule.Application.Compose.write(merged.text, at: log)
            try Rule.Application.Compose.write(version, at: toolchain)
        }

        func holds(_ invocation: Invocation) throws(Rule::Rule.Error) -> Swift.Bool {
            try Self.text(call(invocation.module)) == invocation.program.joined(separator: "\n")
        }

        func documents(of invocation: Invocation) throws(Rule::Rule.Error) -> [Swift.String]? {
            guard try holds(invocation) else { return nil }
            return try Self.text(tree(invocation.module)).map(Invocation.documents)
        }

        func dump(_ invocations: [Invocation]) async throws(Rule::Rule.Error) {
            var waiting: [(invocation: Invocation, sources: [Swift.String])] = []
            for invocation in invocations {
                if let sources = try invocation.sources(), try !holds(invocation) { waiting.append((invocation, sources)) }
            }
            guard !waiting.isEmpty else { return }
            let jobs = try await Rule.Application.Traps.jobs()
            for one in waiting where one.sources.count >= Self.large { _ = try await dump(one.invocation, of: one.sources, jobs: jobs) }
            let dumped: [Swift.Result<Swift.Void, Rule::Rule.Error>] = await Async.Fanout(jobs: jobs).map(waiting.filter { $0.sources.count < Self.large }) { one in
                do throws(Rule::Rule.Error) {
                    _ = try await dump(one.invocation, of: one.sources)
                    return .success(())
                } catch {
                    return .failure(error)
                }
            }
            for case .failure(let error) in dumped { throw error }
        }

        private static let large = 32

        func dump(
            _ invocation: Invocation,
            of sources: [Swift.String],
            jobs: Cardinal = 1
        ) async throws(Rule::Rule.Error) -> (documents: [Swift.String], failure: Swift.String) {
            let dumped = try await Rule.Application.Sweep.Lint.run(invocation.program + (jobs == 1 ? [] : ["-j\(jobs)"]))
            var documents = Invocation.documents(dumped.out + "\n" + dumped.err)
            var failure = ""
            if dumped.code != 0 {
                failure = Rule.Application.Break.Trial.tail(dumped.err.split(separator: "\n").filter { !$0.hasPrefix("{") }.joined(separator: "\n"))
                let read = Swift.Set(documents.compactMap(Invocation.file))
                let missing = sources.filter { !read.contains($0) && !$0.hasPrefix("\(directory)/out/") }
                if !missing.isEmpty { documents += try await invocation.alone(missing, of: sources, at: "\(directory)/\(invocation.module).files") }
            }
            let places = Swift.Dictionary(sources.enumerated().map { ($0.element, $0.offset) }) { first, _ in first }
            documents = documents.enumerated().map { (place: Invocation.file(of: $0.element).flatMap { places[$0] } ?? sources.count, offset: $0.offset, document: $0.element) }
                .sorted { ($0.place, $0.offset) < ($1.place, $1.offset) }.map(\.document)
            Rule.Application.Sweep.remove(call(invocation.module))
            if !documents.isEmpty {
                try Rule.Application.Compose.write(documents.joined(separator: "\n"), at: tree(invocation.module))
                try Rule.Application.Compose.write(invocation.program.joined(separator: "\n"), at: call(invocation.module))
            }
            return (documents, failure)
        }
    }
#endif
