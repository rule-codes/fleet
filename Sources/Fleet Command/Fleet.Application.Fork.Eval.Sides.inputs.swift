#if Command
    import Fleet
    import Fleet_Composition
    import Fleet_Fork

    extension Fleet.Application.Fork.Eval.Sides {
        typealias Side = Fleet.Application.Fork.Input.Side

        static let inputs = 300

        func input(_ counter: Counter, reached: Reached) async throws(Fleet::Fleet.Error) -> Found {
            let folder = "\(fork)/\(Fleet::Fleet.Fork.Input.folder)"
            guard Fleet.CI.Command.text(atPath: "\(folder)/main.swift") != nil else {
                return Found(absent: "the fork has no package in Benchmarks and no \(Fleet::Fleet.Fork.Input.folder)/main.swift")
            }
            _ = try await Side.adapt(original, with: folder, until: counter.end)
            let (before, after) = (try await self.built(original, folder, "original", counter), try await self.built(fork, folder, "fork", counter))
            let theirs = try Fleet.Application.given(await before.answers(over: 0..<Self.inputs))
            let ours = try Fleet.Application.given(await after.answers(over: 0..<Self.inputs))
            let differing = Swift.Set(theirs.differing(from: ours))
            let alike = theirs.cases.filter { number, answers in !differing.contains(number) && !answers.contains { $0.kind == .ends } }.keys.sorted()
            guard !alike.isEmpty else { throw .process("the two sides answer no input alike") }
            let cases = ["--cases", alike.map(Swift.String.init).joined(separator: ",")]
            let floors = (
                before: try Fleet.Application.given(await Self.measured("", of: before, "original", cases, nil, counter)),
                after: try Fleet.Application.given(await Self.measured("", of: after, "fork", cases, nil, counter))
            )
            func counted(_ operations: [Swift.String]) async -> [Found.Pair] {
                var pairs: [Found.Pair] = []
                for operation in operations {
                    let first = await Self.measured(operation, of: before, "original", cases, floors.before, counter)
                    let last = await Self.measured(operation, of: after, "fork", cases, floors.after, counter)
                    pairs.append((operation, first, last))
                }
                return pairs
            }
            var found = Found(await counted(after.operations))
            await found.recount(reached: reached, counted)
            return found
        }

        private func built(_ package: Swift.String, _ folder: Swift.String, _ side: Swift.String, _ counter: Counter) async throws(Fleet::Fleet.Error) -> Side {
            let directory = "\(work)/input/\(side)"
            try await Side.lay(package, with: folder, into: directory)
            return try await Side(built: directory, seed: 1, until: counter.end)
        }

        private static func measured(
            _ operation: Swift.String,
            of side: Side,
            _ name: Swift.String,
            _ cases: [Swift.String],
            _ floor: Fleet::Fleet.Fork.Eval.Amounts?,
            _ counter: Counter
        ) async -> Found.Outcome {
            do throws(Fleet::Fleet.Error) {
                let program = [side.program, "--seed", "\(side.seed)", "--measure", operation] + cases
                let counted = try await counter.count(program, as: "\(name) input \(operation)", variables: side.frameworks)
                return .success(floor.map { counted.less($0) } ?? counted)
            } catch {
                return .failure(error)
            }
        }
    }
#endif
