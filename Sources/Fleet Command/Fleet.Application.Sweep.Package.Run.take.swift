#if Command
    import File_System
    import Process
    import Fleet
    import Fleet_Composition
    import Fleet_Readme
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep.Package.Run {
        var isFetch: Swift.Bool { command.platform == Fleet::Fleet.Sweep.fetch }

        func project(of name: Swift.String) -> Swift.String { Fleet.Application.Release.Try.project(of: name, in: "\(work)/first") }

        mutating func take(_ name: Swift.String, from checkout: Swift.String, since t0: Swift.ContinuousClock.Instant) throws(Fleet::Fleet.Error) -> Swift.Bool {
            do throws(Fleet::Fleet.Error) {
                let readme = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(checkout)/README.md"))
                let step = try Fleet::Fleet.Readme.Step(readme: readme)
                guard step.takesVersion else {
                    _ = try Fleet::Fleet.Readme.released(
                        readme,
                        as: try Fleet.Application.Sweep.Form.release(checkout) { release throws(Sweep::Sweep.Release.Error) in try release.version(of: name) },
                        repository: .init(owner: heads[name]?.owner ?? Fleet::Fleet.organization, name: name),
                        manifest: .init(try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(checkout)/Package.swift")))
                    )
                    throw .configuration("the README's line names no version: \(step.package)")
                }
                let program = try Fleet.Application.Release.Try.program(taking: [(step, checkout)])
                try lay([step], as: name, program: program)
                taken[name] = step
                return true
            } catch {
                say(name, .red, "\(error)", since: t0, kind: .failed)
                return false
            }
        }

        func lay(_ steps: [Fleet::Fleet.Readme.Step], as name: Swift.String, program: Swift.String = "") throws(Fleet::Fleet.Error) {
            let project = project(of: name)
            Fleet.Application.Sweep.remove(project)
            try Fleet.Application.Compose.make("\(project)/Sources/First")
            try Fleet.Application.Compose.make("\(project)/.swiftpm/configuration")
            try Fleet.Application.Compose.write(mirrors + "\n", at: "\(project)/.swiftpm/configuration/mirrors.json")
            try Fleet.Application.Compose.write(Fleet::Fleet.Readme.Step.project(taking: steps), at: "\(project)/Package.swift")
            try Fleet.Application.Compose.write(program, at: "\(project)/Sources/First/main.swift")
        }

        mutating func resolve(
            _ steps: [Fleet::Fleet.Readme.Step],
            as name: Swift.String,
            logs: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (status: Process.Status, text: Swift.String) {
            try lay(steps, as: name)
            scratch = try Self.clean(folder)
            let directory = File.Directory(try Fleet.Application.Compose.path(project(of: name)))
            return try await tool.swift(["package", "resolve", "--scratch-path", scratch], in: directory, log: "\(logs)/\(name).log", timeout: limit(1200))
        }

        mutating func refuse(_ name: Swift.String?, logs: Swift.String) async throws(Fleet::Fleet.Error) {
            guard let name else { return }
            let absent = Fleet::Fleet.Sweep.Fixture.absent
            let ran = try await resolve([.absent(from: name)], as: "absent version", logs: logs)
            guard ran.status != .exited(code: 0), ran.text.contains(absent) else {
                throw .process("a project that asks for \(name) \(absent) was not refused for that: \(Self.last(in: ran.text))")
            }
        }

        mutating func together(logs: Swift.String) async throws(Fleet::Fleet.Error) {
            let green = results.filter { $0.state == .green }.map(\.name)
            guard green.count > 1 else { return }
            let ran = try await resolve(green.compactMap { taken[$0] }, as: "all at once", logs: logs)
            guard ran.status != .exited(code: 0) else { return }
            let why = "the packages of its group do not resolve in one project: \(Self.firstError(in: ran.text) ?? Self.last(in: ran.text))"
            print(why)
            results = results.map { result in
                guard result.state == .green else { return result }
                var result = result
                result.state = .notrun
                result.detail = why
                return result
            }
        }
    }
#endif
