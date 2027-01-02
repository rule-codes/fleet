#if Command
    import Async_Fanout
    import Byte
    import Cardinal
    import File_System
    import Fleet
    import NIST_FIPS_180

    extension Fleet.Application.Traps {
        struct Kept {
            let directory: Swift.String
        }
    }

    extension Fleet.Application.Traps.Kept {
        typealias Invocation = Fleet.Application.Traps.Invocation
        typealias Log = Fleet.Application.Traps.Log

        private var log: Swift.String { "\(directory)/calls.log" }

        private var known: Swift.String { "\(directory)/known.log" }

        private var toolchain: Swift.String { "\(directory)/toolchain" }

        private func tree(_ module: Swift.String) -> Swift.String { "\(directory)/trees/\(module).json" }

        private func call(_ module: Swift.String) -> Swift.String { "\(directory)/trees/\(module).call" }

        private static func text(_ file: Swift.String) throws(Fleet::Fleet.Error) -> Swift.String? {
            let path = try Fleet.Application.Compose.path(file)
            guard File.System.Stat.exists(at: path) else { return nil }
            return try Fleet.Application.Rename.text(at: path)
        }

        func invocations(of targets: [Swift.String] = []) throws(Fleet::Fleet.Error) -> [Invocation] {
            var kept = Log(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(log)))
            if !targets.isEmpty {
                let missing = targets.filter { kept.targets(named: $0).isEmpty }
                guard missing.isEmpty else { throw .unmeasured("no build here holds \(missing.joined(separator: ", ")); run without --again") }
                kept = kept.reached(from: targets)
            }
            let invocations = kept.invocations
            guard !invocations.isEmpty else { throw .unmeasured("the build printed no call of the compiler") }
            return try Self.stamped(invocations, by: kept)
        }

        private static func stamped(_ invocations: [Invocation], by log: Log) throws(Fleet::Fleet.Error) -> [Invocation] {
            var written: [Log.Target: Swift.String] = [:]
            var stamped: [Invocation] = []
            for var invocation in invocations {
                var parts: [Swift.String] = []
                for source in try invocation.sources() ?? [] { parts += [source, try text(source) ?? ""] }
                invocation.stamp = digest(parts)
                if let target = invocation.target { written[target] = invocation.stamp }
                stamped.append(invocation)
            }
            return stamped.map { invocation in
                var invocation = invocation
                let lower = invocation.target.map(log.below) ?? []
                invocation.stamp = digest([invocation.stamp] + lower.compactMap { written[$0] }.sorted())
                return invocation
            }
        }

        private static func digest(_ parts: [Swift.String]) -> Swift.String {
            Swift.String(NIST.FIPS.`180`.SHA256.digest([Byte](utf8: parts.joined(separator: "\u{0}"))).hex)
        }

        func build(_ root: Swift.String, targets: [Swift.String] = []) async throws(Fleet::Fleet.Error) {
            let version = try await Fleet.Application.Sweep.Lint.run(["swift", "--version"]).out
            var kept = Log()
            var known = Log()
            if try Self.text(toolchain) == version, let text = try Self.text(log) {
                kept = Log(text)
                known = try Self.text(self.known).map(Log.init) ?? kept
            }
            if !kept.isWhole || !known.isWhole {
                (kept, known) = (Log(), Log())
                for folder in ["out", "debug", "trees"] { Fleet.Application.Sweep.remove("\(directory)/\(folder)") }
            }
            Fleet.Application.Sweep.remove(toolchain)
            var output = ""
            var failed: Swift.String?
            for target in targets.isEmpty ? [nil] : targets.map(Swift.Optional.some) {
                let built = try await Fleet.Application.Sweep.Lint.run(
                    ["swift", "build", "--package-path", root, "--scratch-path", directory, "--enable-all-traits", "-v"]
                        + (target.map { ["--target", $0] } ?? [])
                )
                let ending = Fleet.Application.Break.Ending(code: built.code, output: built.out + built.err)
                if ending.isKilled { throw .unmeasured("\(ending.said):\n\(Fleet.Application.Break.Trial.tail(built.out + built.err))") }
                output += built.out + "\n" + built.err + "\n"
                if built.code != 0 {
                    failed = built.out + built.err
                    break
                }
            }
            try keep(Log(output), onto: kept, beside: known, of: version, partly: !targets.isEmpty)
            if let failed { throw .unmeasured("the package does not build:\n\(Fleet.Application.Break.Trial.tail(failed))") }
        }

        private func keep(_ new: Log, onto kept: Log, beside known: Log, of version: Swift.String, partly: Swift.Bool) throws(Fleet::Fleet.Error) {
            try Fleet.Application.Compose.make("\(directory)/trees")
            for call in new.calls { Fleet.Application.Sweep.remove(self.call(call.invocation.module)) }
            let current = new.merged(onto: Log(targets: kept.targets, calls: known.calls), partly: partly)
            var all = new.merged(onto: known, partly: true)
            let modules = Swift.Set(current.calls.map(\.invocation.module))
            for call in all.calls where !modules.contains(call.invocation.module) {
                guard try Self.isGone(call.invocation) else { continue }
                all.calls.removeAll { $0.invocation.module == call.invocation.module }
                Fleet.Application.Sweep.remove(self.call(call.invocation.module))
                Fleet.Application.Sweep.remove(tree(call.invocation.module))
            }
            try Fleet.Application.Compose.write(all.text, at: self.known)
            try Fleet.Application.Compose.write(current.text, at: log)
            try Fleet.Application.Compose.write(version, at: toolchain)
        }

        private static func isGone(_ invocation: Invocation) throws(Fleet::Fleet.Error) -> Swift.Bool {
            guard let list = invocation.list, File.System.Stat.exists(at: try Fleet.Application.Compose.path(list)) else { return true }
            for source in try invocation.sources() ?? [] where File.System.Stat.exists(at: try Fleet.Application.Compose.path(source)) { return false }
            return true
        }

        func holds(_ invocation: Invocation) throws(Fleet::Fleet.Error) -> Swift.Bool {
            try Self.text(call(invocation.module)) == invocation.state
        }

        func documents(of invocation: Invocation) throws(Fleet::Fleet.Error) -> [Swift.String]? {
            guard try holds(invocation) else { return nil }
            return try Self.text(tree(invocation.module)).map(Invocation.documents)
        }

        func dump(_ invocations: [Invocation]) async throws(Fleet::Fleet.Error) {
            var waiting: [(invocation: Invocation, sources: [Swift.String])] = []
            for invocation in invocations {
                if let sources = try invocation.sources(), try !holds(invocation) { waiting.append((invocation, sources)) }
            }
            guard !waiting.isEmpty else { return }
            let jobs = try await Fleet.Application.Traps.jobs()
            for one in waiting where one.sources.count >= Self.large { _ = try await dump(one.invocation, of: one.sources, jobs: jobs) }
            let dumped: [Swift.Result<Swift.Void, Fleet::Fleet.Error>] = await Async.Fanout(jobs: jobs).map(waiting.filter { $0.sources.count < Self.large }) { one in
                do throws(Fleet::Fleet.Error) {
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
        ) async throws(Fleet::Fleet.Error) -> (documents: [Swift.String], failure: Swift.String) {
            let dumped = try await Fleet.Application.Sweep.Lint.run(invocation.program + (jobs == 1 ? [] : ["-j\(jobs)"]))
            var documents = Invocation.documents(dumped.out + "\n" + dumped.err)
            var failure = ""
            if dumped.code != 0 {
                failure = Fleet.Application.Break.Trial.tail(dumped.err.split(separator: "\n").filter { !$0.hasPrefix("{") }.joined(separator: "\n"))
                let read = Swift.Set(documents.compactMap(Invocation.file))
                let missing = sources.filter { !read.contains($0) && !$0.hasPrefix("\(directory)/out/") }
                if !missing.isEmpty { documents += try await invocation.alone(missing, of: sources, at: "\(directory)/\(invocation.module).files") }
            }
            let places = Swift.Dictionary(sources.enumerated().map { ($0.element, $0.offset) }) { first, _ in first }
            documents = documents.enumerated().map { (place: Invocation.file(of: $0.element).flatMap { places[$0] } ?? sources.count, offset: $0.offset, document: $0.element) }
                .sorted { ($0.place, $0.offset) < ($1.place, $1.offset) }.map(\.document)
            Fleet.Application.Sweep.remove(call(invocation.module))
            if !documents.isEmpty {
                try Fleet.Application.Compose.write(documents.joined(separator: "\n"), at: tree(invocation.module))
                try Fleet.Application.Compose.write(invocation.state, at: call(invocation.module))
            }
            return (documents, failure)
        }
    }
#endif
