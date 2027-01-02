#if Command
    import File_System
    import Git
    import JSON
    import Process
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep.Package.Run {
        enum Original {
            case alike(because: Swift.String)
            case gap(step: Swift.String, run: (status: Process.Status, text: Swift.String))
            case lost(Swift.String, kind: Sweep::Sweep.Attempt.Kind)
        }
    }

    extension Fleet.Application.Sweep.Package.Run {
        static let originals = "originals"

        mutating func original(
            of name: Swift.String,
            root: Swift.String,
            after test: (status: Process.Status, text: Swift.String),
            in directory: File.Directory,
            logs: Swift.String
        ) async throws(Fleet::Fleet.Error) -> Original {
            let gap = Original.gap(step: "test", run: test)
            guard command.platform == "windows", root == "\(work)/fleet/\(name)", Self.isJudged(test),
                let owner = heads[name]?.owner, owner == Fleet::Fleet.forks, let baseline = graph[name]?.baseline
            else { return gap }
            let dump = try await tool.swift(["package", "dump-package", "--scratch-path", scratch], in: directory, log: "\(logs)/\(name).dump.log", timeout: limit(600))
            let json = Fleet.Application.Sweep.Start.parsed(Swift.String(dump.text.drop { $0 != "{" })) ?? .null
            let folders = Fleet::Fleet.Sweep.Uncompiled.folders(of: json)
            let place = "fleet/\(name)"
            guard Fleet::Fleet.Sweep.Uncompiled(log: test.text, of: place, tests: folders.values).isInTestsAlone else { return gap }

            let originals = "\(work)/\(Self.originals)"
            do throws(Fleet::Fleet.Error) {
                try await Fleet.Application.Sweep.fetch(name, at: .init(sha: baseline.description, owner: owner), into: originals)
            } catch {
                print("the original of \(name) is not at hand: \(error)")
                return Self.lost("\(error)") ?? gap
            }
            var failing: [Swift.String] = []
            var log = test.text
            for target in folders.keys.sorted() {
                let build = try await self.build(target, in: directory, log: "\(logs)/\(name).\(target).log", scratch: scratch)
                guard build.status != .exited(code: 0) else { continue }
                let found = Fleet::Fleet.Sweep.Uncompiled(log: build.text, of: place, tests: folders.values)
                guard Self.isJudged(build), found.isInTestsAlone, found.files.allSatisfy({ Self.isSame($0, in: root, and: "\(originals)/\(name)") }) else {
                    return .gap(step: "build of \(target)", run: build)
                }
                failing.append(target)
                log += "\n\(build.text)"
            }
            let found = Fleet::Fleet.Sweep.Uncompiled(log: log, of: place, tests: folders.values)
            guard !failing.isEmpty, found.files.allSatisfy({ Self.isSame($0, in: root, and: "\(originals)/\(name)") }) else { return gap }

            let apart = try Self.clean("\(folder)-original")
            defer { Fleet.Application.Sweep.remove(apart) }
            let checkout = File.Directory(try Fleet.Application.Compose.path("\(originals)/\(name)"))
            log = ""
            for target in failing {
                let build = try await self.build(target, in: checkout, log: "\(logs)/\(name).\(target).original.log", scratch: apart)
                guard Self.isJudged(build) else { return gap }
                log += "\n\(build.text)"
            }
            let original = Fleet::Fleet.Sweep.Uncompiled(log: log, of: "\(Self.originals)/\(name)", tests: folders.values)
            if let ground = found.ground(in: original) { return .alike(because: ground) }
            return original.tests.isEmpty ? Self.lost(log) ?? gap : gap
        }

        private mutating func build(
            _ target: Swift.String,
            in directory: File.Directory,
            log: Swift.String,
            scratch: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (status: Process.Status, text: Swift.String) {
            try await swiftpm(["build", "--target", target] + command.flags + ["--scratch-path", scratch], in: directory, log: log, seconds: 1500)
        }

        private static func isSame(_ file: Git.Path, in checkout: Swift.String, and original: Swift.String) -> Swift.Bool {
            guard let own = Fleet.Application.Fork.Surface.text("\(checkout)/\(file)"), let other = Fleet.Application.Fork.Surface.text("\(original)/\(file)") else { return false }
            return own.utf8.elementsEqual(other.utf8)
        }

        private static func lost(_ text: Swift.String) -> Original? {
            Fleet::Fleet.Sweep.Outage.kind(in: text).map { .lost("its tests do not compile, and its original could not be built beside it: \(firstError(in: text) ?? last(in: text))", kind: $0) }
        }

        static func isJudged(_ run: (status: Process.Status, text: Swift.String)) -> Swift.Bool {
            guard case .exited(let code) = run.status, code != 0 else { return false }
            return !limited(run.status) && !crashed(run.status) && Fleet::Fleet.Sweep.Outage.crash(in: run.text) == nil
        }
    }
#endif
