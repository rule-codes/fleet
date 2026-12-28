#if Command
    import Byte
    import File_System
    import Git
    import Git_Client
    import JSON
    import Process
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep

    extension Fleet.Application.Sweep.Harness {
        struct Run {
            let command: Fleet.Application.Sweep.Harness
            let work: Swift.String
            let fleet: Swift.String
            let logs: Swift.String
            let platform: Swift.String
            let rule: Swift.String
            let plan: Fleet::Fleet.Composition.Plan.Part
            let heads: [Swift.String: Fleet.Application.Sweep.Head]
            let graph: [Fleet::Fleet.Composition.Plan.Node]
            let tool: Fleet.Application.Compose
            let map: Swift.String?
            var before: [Swift.String: Fleet::Fleet.Sweep.Lint] = [:]
            var after: [Swift.String: Fleet::Fleet.Sweep.Lint] = [:]
            var interfaces: [Swift.String: Swift.String] = [:]
            var changed: Swift.Set<Swift.String> = []
            var refused: Swift.Set<Swift.String> = []

            init(_ command: Fleet.Application.Sweep.Harness) throws(Fleet::Fleet.Error) {
                self.command = command
                let work = try Fleet.Application.Sweep.Part.absolute(command.work)
                self.work = work
                self.fleet = "\(work)/fleet"
                self.logs = "\(work)/harnesslogs"
                self.platform = command.platform.isEmpty ? Fleet.Application.Compose.platformName : command.platform
                self.rule = command.rule.isEmpty ? (CommandLine.arguments.first ?? "rule") : command.rule
                let plan = Fleet::Fleet.Composition.Plan(json: try Fleet.Application.Sweep.read("\(work)/plan.json"))
                guard let part = plan.parts.first(where: { $0.id == command.part }) else {
                    throw .configuration("plan.json has no part \(command.part)")
                }
                self.plan = part
                self.heads = try Fleet.Application.Sweep.heads("\(work)/heads.json")
                self.graph = try Fleet.Application.Sweep.graph("\(work)/graph.json")
                self.tool = .init(platform: platform, configuration: command.configuration)
                self.map = command.map.isEmpty ? nil : try Fleet.Application.Conformances.absolute(command.map)
            }
        }
    }

    extension Fleet.Application.Sweep.Harness.Run {
        mutating func go() async throws(Fleet::Fleet.Error) {
            for directory in [fleet, logs, "\(work)/patches"] { try Fleet.Application.Compose.make(directory) }
            let failed = await Fleet.Application.Sweep.fetch(plan.members, heads: heads, into: fleet)
            for failure in failed { print("fetch failed: \(failure.name): \(failure.error)") }
            var uses: [Swift.String] = []
            if !["fix", "conformances"].contains(command.tool) {
                uses = map == nil ? try await self.uses() : []
                if command.tool == "uses" {
                    let lines = uses.map { $0.hasPrefix("\(fleet)/") ? Swift.String($0.dropFirst(fleet.count + 1)) : $0 }
                    try Fleet.Application.Compose.write(lines.map { $0 + "\n" }.joined(), at: "\(work)/uses-\(platform)-\(plan.id).txt")
                    return
                }
                uses += try fleetwide()
            }
            try Fleet.Application.Compose.write(uses.map { $0 + "\n" }.joined(), at: "\(logs)/uses.txt")
            let fleetwide = !(try fleetwide()).isEmpty
            let depended = Swift.Set(graph.flatMap(\.dependencies))
            for name in plan.tested where checkedOut(name) {
                if command.tool == "retire", !fleetwide, depended.contains(name) {
                    refused.insert(name)
                    continue
                }
                try await change(name)
            }
            var results = try await part()
            if command.tool != "fix", try await lower(results) {
                print("imports lowered; the part is built again")
                Fleet.Application.Sweep.remove("\(work)/logs")
                Fleet.Application.Sweep.remove("\(work)/composed/logs")
                results = try await part()
            }
            try record(results)
        }

        func checkedOut(_ name: Swift.String) -> Swift.Bool {
            let git: File.Path
            do throws(Fleet::Fleet.Error) { git = try Fleet.Application.Compose.path("\(fleet)/\(name)/.git") } catch { git = "/" }
            return File.System.Stat.exists(at: git)
        }

        func uses() async throws(Fleet::Fleet.Error) -> [Swift.String] {
            var arguments: [Swift.String] = []
            let members = Swift.Set(plan.members)
            for name in plan.members where checkedOut(name) {
                arguments.append("\(fleet)/\(name)")
                if !plan.tested.contains(name) { arguments += ["--without-tests", name] }
            }
            for name in command.untested where members.contains(name) { arguments += ["--without-tests", name] }
            for name in command.untraited where members.contains(name) { arguments += ["--without-traits", name] }
            let into = "\(work)/deprecations"
            let run = try await tool.run(
                [rule, "codes", "compose"] + arguments + ["--deprecations-as-warnings", "--build", "--platform", platform, "--into", into],
                shown: "rule codes compose --deprecations-as-warnings --build",
                in: File.Directory(try Fleet.Application.Compose.path(work)),
                log: "\(logs)/deprecations.txt"
            )
            var text = run.text
            do {
                for entry in try Fleet.Application.Sweep.Graph.entries(of: "\(into)/logs") {
                    text += "\n" + (try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(into)/logs/\(entry)")))
                }
            } catch {}
            Fleet.Application.Sweep.remove(into)
            let uses = Fleet::Fleet.Sweep.Harness.uses(in: text, fleet: fleet)
            print("uses of old names: \(uses.count)")
            return uses
        }

        func fleetwide() throws(Fleet::Fleet.Error) -> [Swift.String] {
            let directory = "\(work)/uses"
            guard File.System.Stat.exists(at: try Fleet.Application.Compose.path(directory)) else { return [] }
            var lines: [Swift.String] = []
            for file in try Fleet.Application.Sweep.Failures.files(in: directory) where file.hasSuffix(".txt") {
                let text = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path(file))
                lines += text.split(separator: "\n").map { "\(fleet)/\($0)" }
            }
            return lines
        }

        mutating func change(_ name: Swift.String) async throws(Fleet::Fleet.Error) {
            let root = "\(fleet)/\(name)"
            let directory = File.Directory(try Fleet.Application.Compose.path(root))
            let lint = try await self.lint(name, "before")
            before[name] = lint
            after[name] = lint
            switch command.tool {
            case "fix":
                _ = try await tool.run([rule, "codes", "lint", "--fix"], shown: "rule codes lint --fix", in: directory, log: "\(logs)/\(name).fix.txt")

            case "conformances":
                let scratch = "\(logs)/\(name).scratch"
                let written = try await tool.run(
                    [rule, "codes", "conformances", "--write", "--build", scratch],
                    shown: "rule codes conformances --write",
                    in: directory,
                    log: "\(logs)/\(name).conformances.txt"
                )
                Fleet.Application.Sweep.remove(scratch)
                Fleet.Application.Sweep.remove("\(root)/.build")
                print("\(name): \(Self.last(written.text))")

            case "rename":
                let renamed = try await tool.run(
                    [rule, "codes", "rename", "--log", "\(logs)/uses.txt"] + (map.map { ["--map", $0] } ?? []) + [root],
                    shown: "rule codes rename",
                    in: directory,
                    log: "\(logs)/\(name).rename.txt"
                )
                print("\(name): \(Self.last(renamed.text))")

            default:
                let renamed = try await tool.run(
                    [rule, "codes", "rename", "--log", "\(logs)/uses.txt", root],
                    shown: "rule codes rename",
                    in: directory,
                    log: "\(logs)/\(name).rename.txt"
                )
                let retired = try await tool.run(
                    [rule, "codes", "retire", "--log", "\(logs)/uses.txt", "--renamed", "\(logs)/\(name).rename.txt", root],
                    shown: "rule codes retire",
                    in: directory,
                    log: "\(logs)/\(name).retire.txt"
                )
                print("\(name): \(Self.last(renamed.text)); \(Self.last(retired.text))")
            }
            guard try stage(name) else {
                print("\(name): unchanged")
                return
            }
            after[name] = try await self.lint(name, "after")
            let staged: [Swift.String]
            do throws(Git.Client.Error) {
                staged = try Git.Client().staged(at: directory.path)
            } catch {
                throw .repository("cannot read the change of \(name): \(error)")
            }
            if command.tool != "retire", staged.contains(where: { !$0.hasPrefix("Tests/") }) {
                let compared = try await tool.swift(
                    ["package", "diagnose-api-breaking-changes", heads[name]?.sha ?? "HEAD"],
                    in: directory,
                    log: "\(logs)/\(name).api.txt"
                )
                interfaces[name] = Fleet::Fleet.Sweep.Harness.interface(exitedCleanly: compared.status == .exited(code: 0), output: compared.text)
                Fleet.Application.Sweep.remove("\(root)/.build")
            }
            print("\(name): findings \(before[name]?.total ?? 0) -> \(after[name]?.total ?? 0)")
        }

        mutating func stage(_ name: Swift.String) throws(Fleet::Fleet.Error) -> Swift.Bool {
            let path = try Fleet.Application.Compose.path("\(fleet)/\(name)")
            let patch: [Swift.UInt8]
            do throws(Git.Client.Error) {
                let client = Git.Client()
                try client.add(at: path)
                patch = try client.patch(at: path)
            } catch {
                throw .repository("cannot stage the change of \(name): \(error)")
            }
            guard !patch.isEmpty else { return false }
            let file = try Fleet.Application.Compose.path("\(work)/patches/\(name).patch")
            do throws(File.System.Write.Atomic.Error) {
                try File(file).write.atomic(contentsOf: patch.map(Byte.init(bitPattern:)))
            } catch {
                throw .filesystem("cannot write the patch of \(name): \(error)")
            }
            changed.insert(name)
            return true
        }

        func lint(_ name: Swift.String, _ stage: Swift.String) async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Sweep.Lint {
            let report = "\(logs)/\(name).\(stage).json"
            Fleet.Application.Sweep.remove(report)
            _ = try await tool.run(
                [rule, "codes", "lint", "--report", report],
                shown: "rule codes lint",
                in: File.Directory(try Fleet.Application.Compose.path("\(fleet)/\(name)")),
                log: "\(logs)/\(name).\(stage).txt"
            )
            var json: JSON = .null
            do { json = try Fleet.Application.Sweep.read(report) } catch {}
            return Fleet::Fleet.Sweep.Lint(report: json, root: "\(fleet)/\(name)")
        }

        func part() async throws(Fleet::Fleet.Error) -> [Swift.String: JSON] {
            let part = Fleet.Application.Sweep.Part(
                part: plan.id,
                work: work,
                rule: rule,
                platform: platform,
                configuration: command.configuration,
                untested: command.untested,
                untraited: command.untraited,
                defaults: command.defaults
            )
            do throws(Fleet::Fleet.Error) {
                var run = try Fleet.Application.Sweep.Part.Run(part)
                try await run.go()
            } catch {
                print("the part stopped: \(error)")
            }
            var results: [Swift.String: JSON] = [:]
            for line in try Fleet.Application.Sweep.lines("\(work)/results.jsonl") where results[Swift.String(line["name"])] == nil {
                results[Swift.String(line["name"])] = line
            }
            return results
        }

        mutating func lower(_ results: [Swift.String: JSON]) async throws(Fleet::Fleet.Error) -> Swift.Bool {
            var text = ""
            for directory in ["\(work)/logs", "\(work)/composed/logs"] {
                do {
                    for entry in try Fleet.Application.Sweep.Graph.entries(of: directory) {
                        text += try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(directory)/\(entry)")) + "\n"
                    }
                } catch {}
            }
            text = Fleet::Fleet.Composition.Log.plain(text)
            var lowered: [Swift.String] = []
            for name in plan.tested where changed.contains(name) && Swift.String(results[name]?["state"] ?? .null) == "red" {
                guard let imports = Fleet::Fleet.Sweep.Harness.imports(unusedIn: text, of: name) else { continue }
                for place in imports {
                    let path = try Fleet.Application.Compose.path("\(fleet)/\(place.file)")
                    let source = try Fleet::Fleet.Composition.text(at: path)
                    try Fleet.Application.Compose.write(Fleet::Fleet.Sweep.Harness.lowered(source, line: place.line), at: "\(fleet)/\(place.file)")
                }
                _ = try stage(name)
                lowered.append(name)
            }
            for name in lowered {
                after[name] = try await lint(name, "after")
            }
            if !lowered.isEmpty { print("imports lowered in: \(lowered.joined(separator: " "))") }
            return !lowered.isEmpty
        }

        func record(_ results: [Swift.String: JSON]) throws(Fleet::Fleet.Error) {
            var lines = ""
            var table: [Swift.String] = []
            for name in plan.tested {
                let result = results[name] ?? .object([("state", .string("notrun")), ("detail", .string("the part gave no result"))])
                let state = Swift.String(result["state"])
                let before = before[name] ?? .init(report: .null, root: "\(fleet)/\(name)")
                let after = after[name] ?? before
                let interface = interfaces[name] ?? ""
                let verdict = Fleet::Fleet.Sweep.Harness.Verdict(
                    tool: command.tool,
                    before: before,
                    after: after,
                    changed: changed.contains(name),
                    refused: refused.contains(name),
                    interface: interface,
                    state: state,
                    detail: Swift.String(result["detail"])
                )
                let line = verdict.line(
                    name: name,
                    sha: heads[name].flatMap { Git.Object.ID(rawValue: $0.sha) },
                    tool: command.tool,
                    part: plan.id,
                    before: before,
                    after: after,
                    state: state,
                    interface: interface
                )
                lines += line.owned(by: heads[name]?.owner ?? Fleet.organization).serialize() + "\n"
                table.append("\(verdict.verdict)\t\(name)\t\(before.total) -> \(verdict.kept ? after.total : before.total)\t\(verdict.reason)")
                if !verdict.kept { Fleet.Application.Sweep.remove("\(work)/patches/\(name).patch") }
            }
            try Fleet.Application.Compose.write(lines, at: "\(work)/harness-\(plan.id).jsonl")
            for row in table.sorted() { print(row) }
        }

        static func last(_ text: Swift.String) -> Swift.String {
            text.split(separator: "\n").last { !$0.allSatisfy(\.isWhitespace) }.map(Swift.String.init) ?? ""
        }
    }
#endif
