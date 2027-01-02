#if Command
    import Cardinal
    import Command
    import Console
    import File_System
    import Git
    import Git_Client
    import JSON
    import Kernel
    import Package_Manager
    import Package_Manager_Model
    import Process
    import Fleet
    import Fleet_Composition
    import Fleet_Fork
    import Fleet_Readme
    import Fleet_Shader
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep.Package {
        struct Run {
            let command: Fleet.Application.Sweep.Package
            let work: Swift.String
            let folder: Swift.String
            var scratch: Swift.String
            let end: Swift.ContinuousClock.Instant
            let plan: Fleet::Fleet.Composition.Plan.Part
            let heads: [Swift.String: Fleet.Application.Sweep.Head]
            let graph: [Swift.String: Fleet::Fleet.Composition.Plan.Node]
            var tool: Fleet.Application.Compose
            var results: [Sweep::Sweep.Result] = []
            var mirrors: Swift.String = ""
            var linking: [Swift.String] = []
            var released: Fleet.Application.Sweep.Released? = nil
            var unequipped = ""
            var kit = ""
            var measuring: Fleet.Application.Sweep.Measuring? = nil
            let listing: Fleet.Application.Sweep.Listing?
            var attempts: [Sweep::Sweep.Attempt] = []
            var unpassed: [Sweep::Sweep.Unpassed] = []
            var taken: [Swift.String: Fleet::Fleet.Readme.Step] = [:]
            var step: (began: Swift.ContinuousClock.Instant, allowed: Swift.Duration)? = nil
            let devices: [Fleet::Fleet.Sweep.Device]
            var platforms: [Swift.String]
            var now: @Sendable () -> Swift.ContinuousClock.Instant = { .now }

            init(_ command: Fleet.Application.Sweep.Package) throws(Fleet::Fleet.Error) {
                self.command = command
                self.end = Swift.ContinuousClock.now + .seconds(command.left(now: Swift.Int(Time.Instant.realtime().seconds)))
                let work = try Fleet.Application.Sweep.Part.absolute(command.work)
                self.work = work
                let folder = command.scratch.isEmpty ? "\(work)/scratch" : command.scratch
                self.folder = folder
                self.scratch = folder
                let plan = Fleet::Fleet.Composition.Plan(json: try Fleet.Application.Sweep.read("\(work)/plan.json"))
                guard let part = plan.parts.first(where: { $0.id == command.part }) else {
                    throw .configuration("plan.json has no group \(command.part)")
                }
                self.plan = part
                self.heads = try Fleet.Application.Sweep.heads("\(work)/heads.json")
                self.listing = try .init(in: work)
                var graph: [Swift.String: Fleet::Fleet.Composition.Plan.Node] = [:]
                for node in try Fleet.Application.Sweep.graph("\(work)/graph.json") { graph[node.name] = node }
                self.graph = graph
                self.devices = Fleet::Fleet.Sweep.Device.named(command.platform)
                self.platforms = devices.isEmpty ? [command.platform] : devices.map(\.rawValue)
                self.tool = .init(platform: command.platform)
            }
        }
    }

    extension Fleet.Application.Sweep.Package.Run {
        mutating func measure(
            _ name: Swift.String,
            root: Swift.String,
            logs: Swift.String,
            since t0: Swift.ContinuousClock.Instant
        ) async throws(Fleet::Fleet.Error) -> (detail: Swift.String, proof: Fleet::Fleet.Sweep.Proof?, seconds: Swift.Int?)? {
            try Fleet.Application.Compose.make("\(root)/.swiftpm/configuration")
            try Fleet.Application.Compose.write(mirrors + "\n", at: "\(root)/.swiftpm/configuration/mirrors.json")
            if let listing, !isFetch { try Fleet.Application.Compose.write(listing.list.resolved, at: "\(root)/\(Fleet.Application.Sweep.Pinned.resolved)") }
            self.scratch = try Self.clean(folder)
            let directory = File.Directory(try Fleet.Application.Compose.path(root))
            let log = "\(logs)/\(name).resolve.log"
            var resolve = try await tool.swift(["package", "resolve", "--scratch-path", self.scratch], in: directory, log: log, timeout: limit(1200))
            if Self.limited(resolve.status) || Self.crashed(resolve.status), now() + .seconds(60) < end {
                print("the resolve of \(name) ended with \(resolve.status); once more on a clean scratch folder")
                attempts.append(.init(kind: .machine, detail: "the resolve ended with \(resolve.status)"))
                self.scratch = try Self.clean(folder)
                resolve = try await tool.swift(["package", "resolve", "--scratch-path", self.scratch], in: directory, log: log, timeout: limit(1200))
            }
            let scratch = ["--scratch-path", self.scratch]
            if resolve.status == .exited(code: 0), !File(try Fleet.Application.Compose.path("\(root)/Sources")).stat.isDirectory {
                let dump = try await tool.swift(["package", "dump-package"] + scratch, in: directory, log: "\(logs)/\(name).dump.log", timeout: limit(600))
                guard dump.status == .exited(code: 0) else {
                    judge(name, step: "dump-package", run: dump, since: t0)
                    return nil
                }
                if Self.targetless(dump.text) {
                    say(name, .empty, "it declares no target", since: t0)
                    return nil
                }
            }
            guard resolve.status == .exited(code: 0) else {
                if Fleet::Fleet.Sweep.Outage.refused(in: resolve.text) {
                    say(name, .notrun, "its resolve needs \(Fleet.Application.Compose.Reading.unreadable)", since: t0, kind: .failed)
                } else if let kind = Fleet::Fleet.Sweep.Outage.kind(in: resolve.text) {
                    say(name, .notrun, "the resolve needed the \(kind) and failed: \(Self.firstError(in: resolve.text) ?? "")", since: t0, kind: kind)
                } else if isFetch, resolve.status == .exited(code: 1), let error = Self.firstError(in: resolve.text) {
                    say(name, .red, error, since: t0, kind: .failed)
                } else {
                    judge(name, step: "resolve", run: resolve, since: t0)
                }
                return nil
            }
            if let mismatch = try mismatch() {
                say(name, .notrun, "a dependency did not resolve at the sweep's head: \(mismatch)", since: t0)
                return nil
            }
            guard devices.isEmpty else {
                try await build(name, in: directory, logs: logs, since: t0)
                return nil
            }
            switch command.platform {
            case "windows", Fleet::Fleet.Sweep.defaults:
                let traits = command.platform == "windows" ? ["--enable-all-traits"] : []
                let build = try await swiftpm(["build"] + traits + command.flags + scratch, in: directory, log: "\(logs)/\(name).build.log", seconds: 2700)
                guard build.status == .exited(code: 0) else {
                    judge(name, step: "build", run: build, since: t0)
                    return nil
                }
                let manifest = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(root)/Package.swift"))
                guard manifest.contains("testTarget") else { return ("", .undeclared, nil) }
                let xunit = "\(logs)/\(name).xunit"
                let events = "\(logs)/\(name).events.jsonl"
                Fleet.Application.Sweep.remove(events)
                let isFork = heads[name]?.owner == Fleet::Fleet.forks
                let tested = isFork ? ["--xunit-output", "\(xunit).xml"] + Fleet.Application.Test.events(at: events) : traits
                let test = try await swiftpm(["test"] + tested + command.flags + scratch + Fleet.Application.Test.bound(), in: directory, log: "\(logs)/\(name).test.log", seconds: 1500)
                var reports: [Swift.String] = []
                let stream = isFork ? Fleet.CI.Command.text(atPath: events).flatMap(Fleet::Fleet.Sweep.XUnit.report) : nil
                if let stream { reports.append(stream) }
                for file in (stream == nil ? ["\(xunit)-swift-testing.xml"] : []) + ["\(xunit).xml"] {
                    do { reports.append(try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path(file))) } catch {}
                }
                var found = Fleet::Fleet.Sweep.Unpassed.tests(log: test.text, reports: reports)
                var passed = false
                var excused: [Swift.String] = []
                var apart: (listed: Swift.Int, isWhole: Swift.Bool)?
                if case .exited(let code) = test.status {
                    passed =
                        Fleet::Fleet.Composition.Log.passed(exit: code, test.text)
                        || (stream != nil && Fleet::Fleet.Composition.Log.ended(exit: code, test.text))
                    if !passed, isFork {
                        let list = try await swiftpm(
                            ["test", "list", "--skip-build"] + command.flags + scratch,
                            in: directory,
                            log: "\(logs)/\(name).list.log",
                            seconds: 600
                        )
                        let listed = Fleet::Fleet.Fork.Oracle.Listing(output: list.text).tests
                        found = Fleet::Fleet.Sweep.Unpassed.tests(log: test.text, reports: reports, listed: listed)
                        let written = Fleet.CI.Command.text(atPath: events) ?? ""
                        let whole = reports + Fleet.Application.Sweep.Part.Run.reports(events: written, log: test.text, listed: listed)
                        if Fleet::Fleet.Sweep.Reason(log: test.text).trap != nil {
                            let ran = try await self.apart(name, after: (test.text, whole), listed: listed, in: directory, logs: logs)
                            found = ran.unpassed
                            apart = (listed.count, ran.isWhole)
                        } else if !Fleet::Fleet.Composition.Log.completed(test.text), !found.isEmpty {
                            let named = Swift.Set(found.map(\.test))
                            found += Fleet::Fleet.Fork.Oracle.Listing(tests: listed).missing(in: whole).tests.filter { !named.contains($0) }
                                .map { .init(test: $0, outcome: .failed, reason: "it gave no result") }
                        }
                        excused = Fleet.Application.Sweep.excused(
                            found,
                            apart: apart?.isWhole,
                            exit: code,
                            log: test.text,
                            stating: graph[name]?.differences ?? [],
                            on: command.platform
                        )
                    }
                }
                unpassed += found
                guard passed || !excused.isEmpty else {
                    switch try await original(of: name, root: root, after: test, in: directory, logs: logs) {
                    case .alike(let ground): return ("", .builds(because: ground), nil)
                    case .gap(let step, let run): judge(name, step: step, run: run, since: t0)
                    case .lost(let detail, let kind): say(name, .notrun, detail, since: t0, kind: kind)
                    }
                    return nil
                }
                var proof = Fleet::Fleet.Sweep.Proof(log: test.text)
                if let apart {
                    proof = .apart(listed: apart.listed, unpassed: found, excused: excused.count)
                } else if proof == nil {
                    proof = try Fleet.Application.Sweep.Part.Run.absent(root, on: command.platform, traits: command.platform == Fleet::Fleet.Sweep.defaults)
                }
                let detail = excused.isEmpty ? "" : Fleet.Application.Sweep.excusing(excused)
                return (Fleet::Fleet.Composition.Log.note(detail, test.text), excused.isEmpty || apart != nil ? proof : proof?.excusing(excused.count), nil)

            case Fleet::Fleet.Sweep.fetch:
                let build = try await swiftpm(["build"] + command.flags + scratch, in: directory, log: "\(logs)/\(name).build.log", seconds: 2700)
                guard build.status == .exited(code: 0) else {
                    judge(name, step: "build", run: build, since: t0)
                    return nil
                }
                return ("", .builds(because: "a new project takes it by its version and builds; its own tests are not part of that"), nil)

            default:
                let toolset = "\(work)/embedded-toolset.json"
                let options: JSON = .array((["-enable-experimental-feature", "Embedded"] + linking).map(JSON.string))
                let settings: JSON = .object([("schemaVersion", .string("1.0")), ("swiftCompiler", .object([("extraCLIOptions", options)]))])
                try Fleet.Application.Compose.write(settings.serialize() + "\n", at: toolset)
                let dump = try await tool.swift(["package", "dump-package"] + scratch, in: directory, log: "\(logs)/\(name).dump.log", timeout: limit(600))
                guard dump.status == .exited(code: 0) else {
                    judge(name, step: "dump-package", run: dump, since: t0)
                    return nil
                }
                let json = Fleet.Application.Sweep.Start.parsed(Swift.String(dump.text.drop { $0 != "{" })) ?? .null
                let programs = Fleet::Fleet.Sweep.Embedded.programs(of: json)
                var targets: [Swift.String] = []
                if let target = graph[name]?.target, !target.isEmpty {
                    targets = [target]
                } else {
                    for target in Fleet::Fleet.Sweep.Embedded.targets(of: json) {
                        let declared = json["targets"].array?.first { Swift.String($0["name"]) == target }
                        let path = declared.map { Swift.String($0["path"]) }.flatMap { $0.isEmpty ? nil : $0 } ?? "Sources/\(target)"
                        if try Self.imports(test: "\(root)/\(path)") { continue }
                        targets.append(target)
                    }
                    guard !targets.isEmpty || !programs.isEmpty else {
                        say(
                            name,
                            .notrun,
                            "it has no library target Embedded Swift can build (each is a macro, links swift-syntax or uses a test framework, an integration or test support)",
                            since: t0
                        )
                        return nil
                    }
                }
                guard try await release(name, targets: targets, in: directory, logs: logs, since: t0) else { return nil }
                let embedded = ["--build-system", "native", "--toolset", toolset]
                for target in targets {
                    let build = try await swiftpm(
                        ["build"] + embedded + ["--target", target] + command.flags + scratch,
                        in: directory,
                        log: "\(logs)/\(name).build.log",
                        seconds: 2700
                    )
                    guard build.status == .exited(code: 0) else {
                        judge(name, step: "build", run: build, since: t0)
                        return nil
                    }
                }
                guard !programs.isEmpty else { return ("", .builds(because: "it declares no Embedded test program"), nil) }
                var seconds = 0
                for program in programs {
                    let build = try await swiftpm(
                        ["build"] + embedded + ["--product", program] + command.flags + scratch,
                        in: directory,
                        log: "\(logs)/\(name).build.log",
                        seconds: 2700
                    )
                    guard build.status == .exited(code: 0) else {
                        judge(name, step: "build of \(program)", run: build, since: t0)
                        return nil
                    }
                    let started = now()
                    let run = try await tool.swift(
                        ["run"] + embedded + ["--skip-build"] + command.flags + scratch + [program],
                        in: directory,
                        log: "\(logs)/\(name).test.log",
                        timeout: limit(600)
                    )
                    seconds &+= (now() - started).whole
                    guard run.status == .exited(code: 0) else {
                        judge(name, step: "the Embedded test program \(program)", run: run, since: t0)
                        return nil
                    }
                }
                let detail = programs.count == 1 ? "its Embedded test program passes" : "its \(programs.count) Embedded test programs pass"
                return (detail, .tests(ran: programs.count, passed: programs.count), seconds)
            }
        }

        mutating func apart(
            _ name: Swift.String,
            after whole: (text: Swift.String, reports: [Swift.String]),
            listed: [Swift.String],
            in directory: File.Directory,
            logs: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (unpassed: [Sweep::Sweep.Unpassed], isWhole: Swift.Bool) {
            let end = end
            let now = now
            return try await Fleet.Application.Sweep.Part.Run.apart(
                after: whole,
                listed: listed,
                late: { now() >= end },
                run: { tests, number throws(Fleet::Fleet.Error) in
                    var status = Process.Status.exited(code: 0)
                    var texts: [Swift.String] = []
                    var reports: [Swift.String] = []
                    let filters = Fleet.Application.Sweep.Part.Run.filters(tests: tests, limit: Self.argument)
                    for (index, filter) in filters.enumerated() {
                        let file = "\(logs)/\(name).apart-\(number)-\(index + 1)"
                        let events = "\(file).events.jsonl"
                        Fleet.Application.Sweep.remove(events)
                        let run = try await swiftpm(
                            ["test", "--skip-build", "--filter", filter] + Fleet.Application.Test.events(at: events) + command.flags
                                + ["--scratch-path", scratch] + Fleet.Application.Test.bound(),
                            in: directory,
                            log: "\(file).log",
                            seconds: 1500
                        )
                        var stream = ""
                        do { stream = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path(events)) } catch {}
                        texts.append(run.text)
                        reports += Fleet.Application.Sweep.Part.Run.reports(events: stream, log: run.text, listed: tests)
                        if status == .exited(code: 0) { status = run.status }
                    }
                    print("\(name) apart: \(status), \(tests.count) tests asked")
                    return (status, texts.joined(separator: "\n"), reports)
                }
            )
        }

        static var argument: Swift.Int { 16_000 }

        mutating func build(
            _ name: Swift.String,
            in directory: File.Directory,
            logs: Swift.String,
            since t0: Swift.ContinuousClock.Instant
        ) async throws(Fleet::Fleet.Error) {
            let packages = ["-clonedSourcePackagesDirPath", scratch]
            let listed = try await tool.run(
                [Package.Manager.launcher, "xcodebuild", "-list", "-json"] + packages,
                shown: "xcodebuild -list -json",
                in: directory,
                log: "\(logs)/\(name).list.log",
                timeout: limit(1200)
            )
            guard listed.status == .exited(code: 0) else {
                judge(name, step: "xcodebuild -list", run: listed, since: t0)
                return
            }
            guard let scheme = Fleet::Fleet.Sweep.Device.scheme(listed: listed.text) else {
                say(name, .notrun, "Xcode lists no scheme that builds the whole package", since: t0)
                return
            }
            let prepared = now()
            print("\(name) was resolved and listed in \((prepared - t0).whole) seconds")
            let every = platforms
            let earlier = attempts
            defer { platforms = every }
            for (device, began) in zip(devices, [t0] + devices.dropFirst().map { _ in nil }) {
                platforms = [device.rawValue]
                attempts = earlier
                let admitted = graph[name]?.platforms ?? []
                guard device.admits(admitted) else {
                    say(name, .offplatform, Fleet::Fleet.Sweep.Groups.left(out: device.rawValue, by: admitted))
                    continue
                }
                let start = began ?? now()
                repeat {
                    try await build(name, scheme: scheme, for: device, packages: packages, in: directory, logs: logs, since: start)
                } while again(name)
            }
        }

        mutating func build(
            _ name: Swift.String,
            scheme: Swift.String,
            for device: Fleet::Fleet.Sweep.Device,
            packages: [Swift.String],
            in directory: File.Directory,
            logs: Swift.String,
            since t0: Swift.ContinuousClock.Instant
        ) async throws(Fleet::Fleet.Error) {
            let arguments =
                ["build", "-scheme", scheme, "-destination", "generic/platform=\(device.destination)", "-derivedDataPath", "\(scratch)/xcode"]
                + packages + ["-skipMacroValidation", "-skipPackagePluginValidation", "CODE_SIGNING_ALLOWED=NO"] + command.flags
            let build = try await tool.run(
                [Package.Manager.launcher, "xcodebuild"] + arguments,
                shown: "xcodebuild \(arguments.joined(separator: " "))",
                in: directory,
                log: "\(logs)/\(name).\(device.rawValue).build.log",
                timeout: limit(2700)
            )
            guard build.status == .exited(code: 0) else {
                judge(name, step: "the \(device.destination) build", run: build, since: t0)
                return
            }
            if let mismatch = try mismatch() {
                say(name, .notrun, "Xcode built a dependency at another commit than the sweep's head: \(mismatch)", since: t0)
                return
            }
            say(
                name,
                .green,
                "built for \(device.destination) with the scheme \(scheme)",
                since: t0,
                proof: .builds(because: "a sweep of \(device.destination) builds and runs no test")
            )
        }

        mutating func release(
            _ name: Swift.String,
            targets: [Swift.String],
            in directory: File.Directory,
            logs: Swift.String,
            since t0: Swift.ContinuousClock.Instant
        ) async throws(Fleet::Fleet.Error) -> Swift.Bool {
            guard !targets.isEmpty else { return true }
            if released == nil, unequipped.isEmpty { try await equip(logs: logs) }
            guard let released else {
                say(name, .notrun, "the released toolchain could not be installed: \(unequipped)", since: t0, kind: .failed)
                return false
            }
            kit = Fleet.Application.Sweep.Released.kit
            defer { kit = "" }
            let scratch = try Self.clean("\(folder)-released")
            defer { Fleet.Application.Sweep.remove(scratch) }
            for target in targets {
                let build = try await swiftpm(
                    released.build(target) + command.flags + ["--scratch-path", scratch],
                    in: directory,
                    log: "\(logs)/\(name).released.log",
                    seconds: 2700,
                    with: released.swift
                )
                guard build.status == .exited(code: 0) else {
                    judge(name, step: "build", run: build, since: t0)
                    return false
                }
            }
            return true
        }

        mutating func equip(logs: Swift.String) async throws(Fleet::Fleet.Error) {
            let directory = File.Directory(try Fleet.Application.Compose.path(work))
            let root = "\(work)/released"
            try Fleet.Application.Compose.make(root)
            let log = "\(logs)/released.log"
            var swift = "swift"
            let sdk = Fleet::Fleet.Shader.SDK(url: Fleet::Fleet.Shader.download, checksum: Fleet::Fleet.Shader.checksum, archive: "\(root)/sdk.tar.gz")
            var steps = [sdk.download]
            if !Fleet.Application.Sweep.Released.runs(measuring?.compiler ?? "") {
                swift = "\(root)/usr/bin/swift"
                let archive = "\(root)/toolchain.tar.gz"
                steps =
                    [
                        ["curl", "-sSfL", "--retry", "5", "--retry-all-errors", "-o", archive, Fleet::Fleet.Shader.toolchain],
                        ["tar", "-xzf", archive, "-C", root, "--strip-components=1"],
                        ["rm", archive],
                    ] + steps
            }
            for step in steps {
                let ran = try await tool.run(
                    [Package.Manager.launcher] + step,
                    shown: step.joined(separator: " "),
                    in: directory,
                    log: log,
                    timeout: limit(900)
                )
                guard ran.status == .exited(code: 0) else {
                    unequipped = Self.ending(of: step.prefix(1).joined(), with: ran.status, in: ran.text)
                    return
                }
            }
            let sdks = "\(root)/sdks"
            try Fleet.Application.Compose.make(sdks)
            let measured = try await swiftpm(sdk.measurement, in: directory, log: log, seconds: 900, with: swift)
            guard measured.status == .exited(code: 0) else {
                unequipped = Self.ending(of: "swift package compute-checksum", with: measured.status, in: measured.text)
                return
            }
            if let refusal = sdk.refusal(of: measured.text) {
                unequipped = refusal
                return
            }
            let installed = try await swiftpm(sdk.installation + ["--swift-sdks-path", sdks], in: directory, log: log, seconds: 900, with: swift)
            guard installed.status == .exited(code: 0) else {
                unequipped = Self.ending(of: "swift sdk install", with: installed.status, in: installed.text)
                return
            }
            Fleet.Application.Sweep.remove(sdk.archive)
            released = .init(swift: swift, sdks: sdks)
        }

        mutating func swift(
            _ arguments: [Swift.String],
            with toolchain: Swift.String,
            in directory: File.Directory,
            log: Swift.String,
            seconds: Swift.Int
        ) async throws(Fleet::Fleet.Error) -> (status: Process.Status, text: Swift.String) {
            guard toolchain != "swift" else { return try await tool.swift(arguments, in: directory, log: log, timeout: limit(seconds)) }
            return try await tool.run(
                [toolchain] + arguments,
                shown: "\(toolchain) \(arguments.joined(separator: " "))",
                in: directory,
                log: log,
                timeout: limit(seconds)
            )
        }

        mutating func swiftpm(
            _ arguments: [Swift.String],
            in directory: File.Directory,
            log: Swift.String,
            seconds: Swift.Int,
            with toolchain: Swift.String = "swift"
        ) async throws(Fleet::Fleet.Error) -> (status: Process.Status, text: Swift.String) {
            let first = try await swift(arguments, with: toolchain, in: directory, log: log, seconds: seconds)
            let crash = Self.crashed(first.status) ? "SwiftPM crashed with \(first.status)" : first.status == .exited(code: 0) ? nil : Fleet::Fleet.Sweep.Outage.crash(in: first.text)
            guard let crash else { return first }
            print("\(crash); once more")
            attempts.append(.init(kind: .crashed, detail: crash))
            return try await swift(arguments, with: toolchain, in: directory, log: log, seconds: seconds)
        }

        mutating func limit(_ seconds: Swift.Int) -> Swift.Duration {
            let now = self.now()
            let allowed = Swift.max(.seconds(1), Swift.min(.seconds(seconds), end - now))
            step = (now, allowed)
            return allowed
        }

        var reachedLimit: Swift.Bool {
            guard let step else { return true }
            return now() + .seconds(2) >= step.began + step.allowed
        }

        static func limited(_ status: Process.Status) -> Swift.Bool {
            status == .signaled(signal: 9) || status == .exited(code: 124) || status == .exited(code: 137)
        }

        static func said(in text: Swift.String) -> [Swift.String] {
            Fleet::Fleet.Composition.Log.plain(text).split(whereSeparator: \.isNewline).map(Swift.String.init).filter { line in
                !line.allSatisfy(\.isWhitespace) && !line.contains("'--build-system native' has been deprecated")
            }
        }

        static func last(in text: Swift.String) -> Swift.String {
            said(in: text).last.map { Swift.String($0.prefix(300)) } ?? ""
        }

        static func ending(of step: Swift.String, with status: Process.Status, in text: Swift.String) -> Swift.String {
            let lines = said(in: text).suffix(10).map { Swift.String(Fleet::Fleet.Sweep.Reason.shortened($0).prefix(180)) }
            guard !lines.isEmpty else { return "\(step) ended with \(status) and wrote nothing" }
            return "\(step) ended with \(status) and no error line; the last lines:\n\(lines.joined(separator: "\n"))"
        }

        static func mirrors(_ repositories: [Swift.String], in fleet: Swift.String) -> JSON {
            .object([
                (
                    "object",
                    .array(
                        repositories.flatMap { repository in
                            let name = repository.split(separator: "/").suffix(1).joined()
                            return ["", ".git"].map { suffix in
                                JSON.object([
                                    ("original", .string("https://github.com/\(repository)\(suffix)")),
                                    ("mirror", .string("\(fleet)/\(name)")),
                                ])
                            }
                        }
                    )
                ),
                ("version", .number(1)),
            ])
        }

        static func targetless(_ dump: Swift.String) -> Swift.Bool {
            Fleet.Application.Sweep.Start.parsed(Swift.String(dump.drop { $0 != "{" }))?["targets"].array?.isEmpty == true
        }

        static func crashed(_ status: Process.Status) -> Swift.Bool {
            switch status {
            case .signaled(signal: 4), .signaled(signal: 11), .exited(code: 132), .exited(code: 139): true
            case .exited(let code): Swift.UInt32(truncatingIfNeeded: code) >> 28 == 0xC
            default: false
            }
        }

        static func clean(
            _ folder: Swift.String,
            delete: (File.Path) throws(File.System.Delete.Error) -> Void = { path throws(File.System.Delete.Error) in try File.System.Delete.delete(at: path, contents: .deleted) }
        ) throws(Fleet::Fleet.Error) -> Swift.String {
            for number in 0..<100 {
                let place = number == 0 ? folder : "\(folder)-\(number)"
                let path = try Fleet.Application.Compose.path(place)
                guard File.System.Stat.exists(at: path) else { return place }
                do throws(File.System.Delete.Error) { try delete(path) } catch { print("the scratch folder \(place) could not be removed: \(error)") }
                if !File.System.Stat.exists(at: path) { return place }
            }
            throw .configuration("no scratch folder at \(folder) could be removed")
        }

        mutating func judge(_ name: Swift.String, step: Swift.String, run: (status: Process.Status, text: Swift.String), since t0: Swift.ContinuousClock.Instant) {
            if now() + .seconds(1) >= end {
                say(name, .notrun, "the group's deadline came during \(step)", since: t0)
                return
            }
            let last = Self.last(in: run.text)
            if Self.limited(run.status) {
                if run.status != .exited(code: 124), !reachedLimit {
                    say(name, .notrun, "\(step) was killed while the package ran alone, it may have run out of memory, after: \(last)", since: t0, kind: .memory)
                } else if step == "resolve" {
                    say(name, .notrun, "resolve reached its time limit while the package ran alone, after: \(last)", since: t0, kind: .limit)
                } else {
                    say(name, .red, "\(step) reached its time limit while the package ran alone, after: \(last)", since: t0, kind: .limit)
                }
                return
            }
            if Self.crashed(run.status) {
                if ["resolve", "dump-package"].contains(step) {
                    say(name, .notrun, "SwiftPM crashed in \(step) (\(run.status))", since: t0, kind: .machine)
                } else {
                    let times = attempts.last?.kind == .crashed ? "crashed twice" : "crashed"
                    say(name, .red, "\(step) \(times) while the package ran alone (\(run.status)): \(last)", since: t0, kind: .crashed)
                }
                return
            }
            let error = Self.firstError(in: run.text)
            if let owner = Self.owner(in: run.text), let error, owner != name {
                say(name, .notbuilt, "it depends on \(owner): \(error)", since: t0)
                return
            }
            let detail = error ?? Self.ending(of: step, with: run.status, in: run.text)
            if let crash = Fleet::Fleet.Sweep.Outage.crash(in: run.text) {
                say(name, .red, "the compiler crashed twice: \(detail == crash ? crash : "\(detail) \(crash)")", since: t0, kind: .crashed)
                return
            }
            if let kind = Fleet::Fleet.Sweep.Outage.unjudged(step: step, killed: false, error: error ?? "\(step) ended with \(run.status): \(last)", log: run.text) {
                say(name, .notrun, "\(step) failed without a verdict on the package: \(detail)", since: t0, kind: kind)
                return
            }
            let tests = Fleet::Fleet.Sweep.Reason(log: run.text).failed
            say(name, .red, detail, since: t0, kind: .failed, tests: tests.isEmpty ? nil : tests)
        }

        func mismatch() throws(Fleet::Fleet.Error) -> Swift.String? {
            try Fleet.Application.Sweep.Pinned.mismatch(in: "\(scratch)/checkouts", at: heads, mirrors: "\(work)/fleet")
        }

        static func firstError(in text: Swift.String) -> Swift.String? {
            let lines = Fleet::Fleet.Composition.Log.plain(text).filter { $0 != "\r" }.split(separator: "\n")
            let signs = [": error: ", ": fatal error", "recorded an issue", "✘", "Fatal error", "Assertion failed", "Precondition failed", "exited with signal"]
            guard let line = lines.first(where: Fleet::Fleet.Sweep.Reason.compiler) ?? lines.first(where: { line in signs.contains { line.contains($0) } || line.hasPrefix("error: ") })
            else { return nil }
            var shown = Swift.String(line)
            for marker in ["fleet", "checkouts"] {
                for separator in ["/", "\\"] {
                    if let range = shown.firstRange(of: "\(separator)\(marker)\(separator)") {
                        shown = marker + "/" + shown[range.upperBound...]
                        return Swift.String(shown.prefix(400))
                    }
                }
            }
            return Swift.String(shown.prefix(400))
        }

        static func owner(in text: Swift.String) -> Swift.String? {
            let lines = Fleet::Fleet.Composition.Log.plain(text).split(separator: "\n")
            guard let line = lines.first(where: Fleet::Fleet.Sweep.Reason.compiler) else { return nil }
            for separator in ["/", "\\"] {
                if let range = line.firstRange(of: "\(separator)checkouts\(separator)") {
                    let name = line[range.upperBound...].prefix { $0 != "/" && $0 != "\\" }
                    return name.isEmpty ? nil : Swift.String(name)
                }
            }
            return nil
        }

        static func imports(test directory: Swift.String) throws(Fleet::Fleet.Error) -> Swift.Bool {
            try Fleet.Application.Allocations.swiftFiles(under: directory).contains { file in
                Fleet.CI.Command.text(atPath: file).map(Fleet::Fleet.Sweep.Embedded.imports) == true
            }
        }
    }

    extension Fleet.Application.Sweep.Package.Run {

        mutating func say(
            _ name: Swift.String,
            _ state: Sweep::Sweep.State,
            _ detail: Swift.String,
            since started: Swift.ContinuousClock.Instant? = nil,
            proof: Fleet::Fleet.Sweep.Proof? = nil,
            testSeconds: Swift.Int? = nil,
            kind: Sweep::Sweep.Attempt.Kind? = nil,
            tests: [Swift.String]? = nil
        ) {
            if let kind = kind ?? (state == .green ? .passed : nil) {
                attempts.append(.init(kind: kind, detail: kind == .passed ? "" : Swift.String(detail.prefix(300)), tests: tests))
            }
            let seconds = started.map { (now() - $0).whole }
            let detail = kit.isEmpty ? detail : "\(kit): \(detail)"
            for platform in platforms {
                let result = Sweep::Sweep.Result(
                    name: name,
                    owner: heads[name]?.owner ?? Fleet.organization,
                    sha: heads[name].flatMap { Git.Object.ID(rawValue: $0.sha) },
                    state: state,
                    detail: detail,
                    part: plan.id,
                    platform: platform,
                    testing: testSeconds.map { Cardinal(UInt(clamping: $0)) },
                    seconds: seconds.map { Cardinal(UInt(clamping: $0)) },
                    measurement: measuring?.measurement(
                        of: name,
                        check: check(on: platform),
                        roots: isFetch ? [project(of: name)] : ["\(work)/fleet/\(name)", "\(work)/fleet/\(name)/Tests"],
                        checkouts: "\(scratch)/checkouts"
                    ),
                    attempts: attempts.isEmpty ? nil : attempts
                ).proved(by: proof).naming(unpassed)
                results.append(result)
                let shown = state == .red ? Fleet::Fleet.Sweep.Reason.limit : 200
                print("\(result.state) \(name) \(devices.count > 1 ? "\(platform) " : "")\(result.detail.prefix(Swift.max(0, shown)))")
            }
        }

        mutating func go() async throws(Fleet::Fleet.Error) {
            let started = now()
            let logs = "\(work)/logs"
            let fleet = "\(work)/fleet"
            try Fleet.Application.Compose.make(logs)
            let version = try await tool.swift(["--version"], in: File.Directory(try Fleet.Application.Compose.path(work)), log: "\(logs)/swift.txt")
            let measuring = Fleet.Application.Sweep.Measuring(graph: graph, version: version.text, machine: command.image)
            self.measuring = measuring
            let toolchain = Sweep::Sweep.Toolchain(part: plan.id, swift: measuring.compiler, image: command.image)
            for folder in try folders() { try Fleet.Application.Compose.write(try toolchain.written().serialize() + "\n", at: "\(folder.path)/toolchain-\(plan.id).json") }
            if command.platform == "embedded" {
                let target = try await tool.swift(["-print-target-info"], in: File.Directory(try Fleet.Application.Compose.path(work)), log: "\(logs)/target.json")
                let info = Fleet.Application.Sweep.Start.parsed(Swift.String(target.text.drop { $0 != "{" })) ?? .null
                linking = Fleet::Fleet.Sweep.Embedded.linking(info: info) { path in
                    var found = false
                    do { found = File.System.Stat.exists(at: try Fleet.Application.Compose.path(path)) } catch {}
                    return found
                }
            }
            let failed = await Fleet.Application.Sweep.fetch(plan.members, heads: heads, into: fleet)
            var unfetched: [Swift.String: Swift.String] = [:]
            for (name, error) in failed { unfetched[name] = error }
            let renames = Fleet.Application.Sweep.renames(in: heads)
            for name in plan.members where unfetched[name] == nil {
                do throws(Fleet::Fleet.Error) {
                    try Fleet.Application.Sweep.Form.apply(to: "\(fleet)/\(name)", renames: renames)
                } catch {
                    unfetched[name] = "\(error)"
                }
            }
            let fetched = plan.members.filter { unfetched[$0] == nil }
            self.mirrors = Self.mirrors(fetched.compactMap { name in heads[name].map { "\($0.owner)/\(name)" } }, in: fleet).serialize()
            try Fleet.Application.Compose.write(mirrors + "\n", at: "\(work)/mirrors.json")
            tool.mirrors = try Fleet.Application.Compose.path("\(work)/mirrors.json")
            do throws(Fleet::Fleet.Error) {
                try await measure(fleet: fleet, logs: logs, unfetched: unfetched)
            } catch {
                for name in plan.tested where !results.contains(where: { $0.name == name }) {
                    say(name, .notrun, "the group stopped: \(error)")
                }
                try record(since: started)
                throw error
            }
            try record(since: started)
        }

        mutating func measure(fleet: Swift.String, logs: Swift.String, unfetched: [Swift.String: Swift.String]) async throws(Fleet::Fleet.Error) {
            if isFetch { try await refuse(plan.tested.first { unfetched[$0] == nil }, logs: logs) }
            for name in plan.tested {
                let t0 = now()
                attempts = []
                if t0 >= end {
                    say(name, .notrun, "the part's time ran out before this package")
                    continue
                }
                if heads[name]?.isUnreadable == true {
                    say(name, .notrun, Fleet::Fleet.Sweep.Outage.beyond, since: t0, kind: .failed)
                    continue
                }
                if !devices.isEmpty, try reuse(name) { continue }
                if let error = unfetched[name] {
                    attempts = Fleet.Application.Sweep.unfetched(error)
                    say(name, .notrun, "its checkout could not be fetched: \(error)")
                    continue
                }
                repeat { try await once(name, fleet: fleet, logs: logs, since: t0) } while again(name)
            }
            if isFetch { try await together(logs: logs) }
        }

        mutating func once(_ name: Swift.String, fleet: Swift.String, logs: Swift.String, since t0: Swift.ContinuousClock.Instant) async throws(Fleet::Fleet.Error) {
            unpassed = []
            if isFetch, try !take(name, from: "\(fleet)/\(name)", since: t0) { return }
            guard var green = try await measure(name, root: isFetch ? project(of: name) : "\(fleet)/\(name)", logs: logs, since: t0) else { return }
            if ["windows", Fleet::Fleet.Sweep.defaults].contains(command.platform),
                File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(fleet)/\(name)/Tests/Package.swift"))
            {
                guard let nested = try await measure(name, root: "\(fleet)/\(name)/Tests", logs: logs, since: t0) else { return }
                green.detail = [green.detail, nested.detail].filter { !$0.isEmpty }.joined(separator: "; ")
                green.proof = if let first = green.proof, let second = nested.proof { first + second } else { nil }
            }
            say(name, .green, green.detail, since: t0, proof: green.proof, testSeconds: green.seconds)
        }

        mutating func again(_ name: Swift.String, at instant: Swift.ContinuousClock.Instant? = nil) -> Swift.Bool {
            guard let last = results.last, last.name == name, last.state == .notrun,
                attempts.last?.kind.isOutside == true, Fleet::Fleet.Sweep.Outage.trailing(attempts) < Fleet::Fleet.Sweep.Outage.most,
                (instant ?? now()) + .seconds(60) < end
            else { return false }
            print("\(name) failed by the machine or the network, not by the package; it runs again")
            results = Swift.Array(results.dropLast(platforms.count))
            return true
        }

        func check(on platform: Swift.String) -> Swift.String {
            Fleet.Application.Sweep.Measuring.check(.package, Fleet.Application.Sweep.Released.settings(platform: platform, flags: command.flags))
        }

        func shard() throws(Fleet::Fleet.Error) -> Fleet.Application.Sweep.Listing.Shard? {
            guard let measuring else { return nil }
            return try .init(in: work, id: plan.id, measuring: measuring, kinds: platforms)
        }

        mutating func reuse(_ name: Swift.String) throws(Fleet::Fleet.Error) -> Swift.Bool {
            guard let head = heads[name], let shard = try shard() else { return false }
            var kept: [Sweep::Sweep.Result] = []
            for platform in platforms {
                guard let result = try shard.result(of: name, owner: head.owner, platform: platform, check: check(on: platform)) else { return false }
                kept.append(result)
            }
            for (platform, result) in zip(platforms, kept) {
                try shard.keep(result, platform: platform, check: check(on: platform))
                var result = result
                result.reuse(at: try head.commit(of: name), in: plan.id)
                results.append(result)
                print("\(result.state) \(name) \(platform) \(result.detail)")
            }
            return true
        }

        func folders() throws(Fleet::Fleet.Error) -> [(path: Swift.String, platform: Swift.String)] {
            guard devices.count > 1 else { return [(work, command.platform)] }
            let names = command.platform.split(separator: ",").map(Swift.String.init)
            for name in names { try Fleet.Application.Compose.make("\(work)/\(name)") }
            return names.map { ("\(work)/\($0)", $0) }
        }

        func record(since started: Swift.ContinuousClock.Instant) throws(Fleet::Fleet.Error) {
            Fleet.Application.Sweep.remove(scratch)
            if let shard = try shard() {
                for result in results where result.origin == nil {
                    if let platform = result.platform { try shard.keep(result, platform: platform, check: check(on: platform)) }
                }
            }
            let seconds = (now() - started).whole
            let timing = try Sweep::Sweep.Timing(part: plan.id, seconds: Cardinal(UInt(clamping: seconds))).written().serialize() + "\n"
            let measured = Swift.Dictionary(grouping: results, by: \.platform)
            for folder in try folders() {
                let lines = try measured[folder.platform, default: []].map { result throws(Fleet::Fleet.Error) in try result.written().serialize() + "\n" }.joined()
                for suffix in ["", "-\(plan.id)"] {
                    try Fleet.Application.Compose.write(timing, at: "\(folder.path)/timing\(suffix).json")
                    try Fleet.Application.Compose.write(lines, at: "\(folder.path)/results\(suffix).jsonl")
                }
            }
            let counts = Swift.Dictionary(grouping: results) { $0.state.rawValue }.mapValues(\.count)
            print("results: \(counts.sorted { $0.key < $1.key }.map { "\($0.key) \($0.value)" }.joined(separator: ", "))")
        }
    }
#endif
