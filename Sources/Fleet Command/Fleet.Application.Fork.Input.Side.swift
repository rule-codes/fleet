#if Command
    import Async_Fanout
    import File_System
    import Package_Manager_Model
    import Process
    import Fleet
    import Fleet_Fanout
    import Fleet_Composition
    import Fleet_Fork

    extension Fleet.Application.Fork.Input {
        struct Side: Sendable {
            let program: Swift.String
            let kept: Swift.String
            let seed: Swift.Int
            let operations: [Swift.String]
            let causes: [Swift.String]
            let frameworks: [Swift.String]
            let end: Swift.ContinuousClock.Instant
        }
    }

    extension Fleet.Application.Fork.Input.Side {
        typealias Answers = Fleet::Fleet.Fork.Input.Answers
        typealias Program = Fleet::Fleet.Fork.Input.Program

        static let environment = ["SWIFT_BACKTRACE=enable=no", "SWIFT_DETERMINISTIC_HASHING=1"]

        #if os(Linux)
            static let patch = "original-linux.patch"
        #elseif os(Windows)
            static let patch = "original-windows.patch"
        #else
            static let patch = "original-macos.patch"
        #endif

        static func adapt(_ original: Swift.String, with folder: Swift.String, until end: Swift.ContinuousClock.Instant) async throws(Fleet::Fleet.Error) -> Swift.Bool {
            guard let text = Fleet.CI.Command.text(atPath: "\(folder)/\(Self.patch)") else { return false }
            let name = ".rule-\(Self.patch)"
            try Fleet.Application.Compose.write(text, at: "\(original)/\(name)")
            defer { Fleet.Application.Sweep.remove("\(original)/\(name)") }
            let applied = try await Fleet.Application.Sweep.step(["git", "apply", name], in: original, until: end)
            guard applied.code == 0 else { throw .process("\(Self.patch) does not apply to the original: \(applied.err.prefix(400))") }
            return true
        }

        static func directory(for package: Swift.String, as side: Swift.String, in work: Swift.String) -> Swift.String {
            "\(work)/\(side)-of-\(Self.identity(of: package))"
        }

        private static func identity(of package: Swift.String) -> Swift.String {
            package.split(separator: "/").suffix(1).joined()
        }

        static func lay(_ package: Swift.String, with folder: Swift.String, into directory: Swift.String) async throws(Fleet::Fleet.Error) {
            let member = try Fleet::Fleet.Composition.Member(checkout: File.Directory(try Fleet.Application.Compose.path(package)))
            let libraries = member.manifest.products.filter { product in
                if case .library = product.kind { return true }
                return false
            }
            let plain = Swift.Set(libraries.filter { $0.kind == .library(.automatic) }.map(\.targets))
            let products = libraries.filter { $0.kind == .library(.automatic) || !plain.contains($0.targets) }
            let identity = Self.identity(of: package)
            try await Fleet.Application.Conformances.copy(folder, to: "\(directory)/Sources", build: ".build", following: true)
            for platform in ["linux", "macos", "windows"] { Fleet.Application.Sweep.remove("\(directory)/Sources/original-\(platform).patch") }
            try Fleet.Application.Compose.write(Program.source + "\n", at: "\(directory)/Sources/\(Program.support)")
            let defaults = member.manifest.traits.filter { "\($0.name)" == "default" }.flatMap { $0.enabledTraits.map { "\($0)" } }.sorted()
            let stated = Fleet.CI.Command.text(atPath: "\(folder)/\(Fleet::Fleet.Fork.Input.traits)").map(Fleet::Fleet.Fork.Input.traits(stated:))
            Fleet.Application.Sweep.remove("\(directory)/Sources/\(Fleet::Fleet.Fork.Input.traits)")
            let traits = stated ?? (defaults.isEmpty ? nil : defaults)
            try Fleet.Application.Compose.write(
                Program.manifest(of: package, named: identity, products: products.map { "\($0.name)" }, traits: traits),
                at: "\(directory)/Package.swift"
            )
        }

        init(built directory: Swift.String, seed: Swift.Int, until end: Swift.ContinuousClock.Instant) async throws(Fleet::Fleet.Error) {
            let log = "\(directory)/build.log"
            let built = try await Fleet.Application.Compose().swift(["build", "-c", "release"], in: File.Directory(try Fleet.Application.Compose.path(directory)), log: log)
            guard case .exited(code: 0) = built.status else {
                throw .process("the program does not build: \(Fleet::Fleet.Composition.Log.failure(in: built.text) ?? "\(built.status)"); see \(log)")
            }
            let shown = try await Fleet.Application.Sweep.step(["swift", "build", "-c", "release", "--show-bin-path"], in: directory, until: end)
            guard let line = shown.out.split(separator: "\n").first(where: { $0.hasPrefix("/") }) else {
                throw .process("swift build names no folder of products")
            }
            let program = "\(line)/\(Program.name)"
            let frameworks = try await Fleet.Application.Fork.frameworks(until: end)
            let named = try await Fleet.Application.Sweep.step(frameworks + [program, "--names"], until: end)
            let operations = Program.names("operation", in: named.out)
            guard !operations.isEmpty else {
                throw .process("the program names no operation and ended \(named.code): \((named.out + named.err).prefix(400))")
            }
            self.init(program: program, kept: "\(directory)/kept", seed: seed, operations: operations, causes: Program.names("cause", in: named.out), frameworks: frameworks, end: end)
        }

        static func parts(of numbers: Swift.Range<Swift.Int>) -> [Swift.Range<Swift.Int>] {
            var parts: [Swift.Range<Swift.Int>] = []
            var left = numbers
            while !left.isEmpty {
                parts.append(left.prefix(1_000))
                left = left.dropFirst(1_000)
            }
            return parts
        }

        func answers(over numbers: Swift.Range<Swift.Int>) async -> Swift.Result<Answers, Fleet::Fleet.Error> {
            Fleet.Application.Sweep.remove(kept)
            do throws(Fleet::Fleet.Error) { try Fleet.Application.Compose.make(kept) } catch { return .failure(error) }
            let parts = Self.parts(of: numbers).map { [kept] part in
                Part(numbers: Swift.Array(part)) { first in
                    ["--from", "\(first)", "--count", "\(part.drop { $0 < first }.count)", "--keep", "\(kept)/\(part.lowerBound)"]
                }
            }
            return await merged(parts)
        }

        func texts(of numbers: Swift.Set<Swift.Int>, over all: Swift.Range<Swift.Int>) -> Answers {
            var texts = Answers()
            for part in Self.parts(of: all) where numbers.contains(where: part.contains) {
                let lines = (Fleet.CI.Command.text(atPath: "\(kept)/\(part.lowerBound)") ?? "").split(separator: "\n")
                let asked = lines.filter { line in Swift.Int(line.prefix { $0 != "\t" }).map(numbers.contains) == true }
                _ = texts.take(asked.joined(separator: "\n"))
            }
            return texts
        }

        func answers(_ cases: [(number: Swift.Int, without: [Swift.Int])], showing: Swift.Bool = false) async -> Swift.Result<Answers, Fleet::Fleet.Error> {
            var parts: [Part] = []
            var left = Swift.ArraySlice(cases.sorted { $0.number < $1.number })
            while !left.isEmpty {
                let asked = left.prefix(200)
                left = left.dropFirst(200)
                parts.append(
                    .init(numbers: asked.map(\.number)) { first in
                        let named = asked.drop { $0.number < first }.map { "\($0.number):\($0.without.map(Swift.String.init).joined(separator: "."))" }
                        return ["--cases", named.joined(separator: ",")] + (showing ? ["--show"] : [])
                    }
                )
            }
            return await merged(parts)
        }

        private func merged(_ parts: [Part]) async -> Swift.Result<Answers, Fleet::Fleet.Error> {
            let found = await Async.Fanout().map(parts) { part in await self.answers(part) }
            var all = Answers()
            for (answers, _) in found {
                for (number, given) in answers.cases { all.cases[number] = given }
                for (number, input) in answers.inputs { all.inputs[number] = input }
            }
            guard let error = found.lazy.compactMap(\.error).first else { return .success(all) }
            return .failure(.process("\(error); \(program): \(all.progress(of: parts.flatMap(\.numbers).count))"))
        }

        private func answers(_ part: Part) async -> (answers: Answers, error: Fleet::Fleet.Error?) {
            var answers = Answers()
            do throws(Fleet::Fleet.Error) {
                while let next = part.next(after: answers, of: operations.count) {
                    let ran = try await run(["--seed", "\(seed)", "--skip", "\(answers.cases[next]?.count ?? 0)"] + part.arguments(next))
                    if answers.take(ran.out) { break }
                    guard left > 0 else { throw .process("the time was up") }
                    if let reached = part.next(after: answers, of: operations.count) {
                        _ = answers.end(at: (reached, 0), of: operations.count, "\(ran.code)")
                    }
                }
            } catch {
                return (answers, error)
            }
            return (answers, nil)
        }

        private var left: Swift.Int { (end - Swift.ContinuousClock.now).whole }

        private func run(_ arguments: [Swift.String]) async throws(Fleet::Fleet.Error) -> (out: Swift.String, code: Swift.Int) {
            let left = left
            guard left > 0 else { throw .process("the time was up") }
            let output = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) -> Process.Output in
                do throws(Process.Error) {
                    return try Process.Spawn.run(
                        .init(
                            executable: "/usr/bin/env",
                            arguments: Self.environment + frameworks + [program] + arguments,
                            stdout: .pipe,
                            stderr: .pipe,
                            directory: nil,
                            timeout: .seconds(left)
                        )
                    )
                } catch {
                    throw .process("cannot run \(program): \(error)")
                }
            }
            let text = output.output
            switch output.status {
            case .exited(let code): return (text, Swift.Int(code))
            case .signaled(let signal), .stopped(let signal): return (text, 128 + Swift.Int(signal))
            }
        }
    }
#endif
