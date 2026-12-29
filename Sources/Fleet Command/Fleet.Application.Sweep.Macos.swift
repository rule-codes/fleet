#if Command
    package import Command
    import Console
    import Environment
    import File_System
    import JSON
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_Policy
    import Fleet_Composition

    extension Fleet.Application.Sweep {
        @Memberwise
        package struct Macos: Sendable, Command::Command.`Protocol` {
            package var task: Swift.String = ""
            package var only: Swift.String = ""
            package var work: Swift.String = ""
            package var into: Swift.String = ""
            package var built: Swift.String = ""
            package var rule: Swift.String = ""
        }
    }

    extension Fleet.Application.Sweep.Macos {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "macos",
                abstract: "Run one task of the workflow macos on a package and write what it found.",
                discussion: """
                    The tasks: probe (the runner's toolchain), pkg (swift test on --only: owner/repo[@ref], optionally \
                    followed by arguments for swift test; every trait builds unless they name traits or the repository is a fork in rule-forks; with --repeat N among them the \
                    built tests run N times in all, and each test that failed is named with its count; without it, \
                    a run whose exact inputs an earlier one beside --into measured takes that result), rule-source \
                    (rule codes ci -- source, strict, on --only) and fork-surface (rule codes fork surface on the forks \
                    in --only, as pushed: its exit status is the task's. rule codes lint --fix then runs on a copy of each, \
                    with a line of its own; nothing is pushed). Without --only, it reads \
                    inputs.only from the event file GITHUB_EVENT_PATH. A repository that git cannot read without a token \
                    is private: its name is masked in the log, PRIVATE=1 goes to GITHUB_ENV, only the counts are printed \
                    and nothing is written to --into. Otherwise --into gets summary.txt, the log (log-tail.txt for pkg, \
                    log.txt else), errors.txt when it failed, and what the task leaves. A command that writes nothing for 900 s, and \
                    everything after 75 minutes, below the workflow's 90, is ended, so what a hung run wrote is kept. The exit status is the task's own.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.task, name: .long(.literal("task")), placeholder: "task", help: .init(abstract: "probe, pkg, rule-source or fork-surface."))
                Command::Command.Option(\.only, name: .long(.literal("only")), placeholder: "owner/repo[@ref] ...", help: .init(abstract: "What the task runs on (default: inputs.only of the event)."))
                Command::Command.Option(\.work, name: .long(.literal("work")), placeholder: "directory", help: .init(abstract: "A directory for clones and logs (default: RUNNER_TEMP/w)."))
                Command::Command.Option(\.into, name: .long(.literal("into")), placeholder: "directory", help: .init(abstract: "The directory for what the task found."))
                Command::Command.Option(\.built, name: .long(.literal("built")), placeholder: "commit", help: .init(abstract: "The commit of rule this command was built from, named in rule.txt."))
                Command::Command.Option(\.rule, name: .long(.literal("rule")), placeholder: "file", help: .init(abstract: "The rule program the tasks run as (default: this program)."))
            }
        }

        package static let tasks: [Swift.String] = ["probe", "pkg", "rule-source", "fork-surface"]

        package static func repositories(_ only: Swift.String) -> [Swift.String] {
            only.split(separator: " ").compactMap { word in
                let repository = Swift.String(word.prefix { $0 != "@" })
                return Self.named(repository) ? repository : nil
            }
        }

        package static func named(_ repository: Swift.String) -> Swift.Bool {
            let parts = repository.split(separator: "/", omittingEmptySubsequences: false)
            let allowed = { (character: Swift.Character) in character.isASCII && (character.isLetter || character.isNumber || "_.-".contains(character)) }
            return parts.count == 2 && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy(allowed) }
        }

        package static func test(_ only: Swift.String) -> (value: Swift.String, arguments: [Swift.String], runs: Swift.Int) {
            let words = only.split(separator: " ").map(Swift.String.init)
            var given = words.dropFirst()
            var runs = 1
            let before = given.prefix { $0 != "--repeat" }
            let after = given.dropFirst(before.count + 1)
            if let count = after.first.flatMap({ Swift.Int($0) }), count > 0 {
                runs = count
                given = before + after.dropFirst()
            }
            let forked = words.first?.hasPrefix("\(Fleet::Fleet.forks)/") ?? false
            let traits = forked || given.contains { $0.contains("trait") } ? [] : ["--enable-all-traits"]
            return (words.first ?? "", traits + given, runs)
        }

        package static func ran(_ plain: Swift.String) -> Swift.Bool {
            plain.contains("Test run with ") || plain.contains("Executed ")
        }

        package static func failed(of plain: Swift.String) -> Swift.Set<Swift.String> {
            var names: Swift.Set<Swift.String> = []
            for line in plain.split(separator: "\n") {
                if let rest = Self.text(after: "Test Case '", in: line), let name = Self.text(before: "' failed", in: rest) {
                    names.insert(Swift.String(name))
                } else if line.contains("✘") || line.contains("􀢄"), let rest = Self.text(after: " Test ", in: line) {
                    guard !rest.hasPrefix("run with ") else { continue }
                    if let name = Self.text(before: " failed after ", in: rest) ?? Self.text(before: " recorded an issue", in: rest) {
                        names.insert(Swift.String(name))
                    }
                }
            }
            return names
        }

        private static func text(after mark: Swift.String, in line: Swift.Substring) -> Swift.Substring? {
            guard let found = line.firstRange(of: mark) else { return nil }
            return line[found.upperBound...]
        }

        private static func text(before mark: Swift.String, in line: Swift.Substring) -> Swift.Substring? {
            guard let found = line.firstRange(of: mark) else { return nil }
            return line[..<found.lowerBound]
        }

        package static func tally(_ runs: [(code: Swift.Int32, output: Swift.String)]) -> [Swift.String] {
            let counts = Swift.Dictionary(grouping: runs.flatMap { Self.failed(of: $0.output) }) { $0 }.mapValues(\.count)
            let failures = runs.count { $0.code != 0 }
            return ["repeat: \(failures) of \(runs.count) runs failed"]
                + counts.sorted { $0.key < $1.key }.map { "repeat: failed in \($0.value) of \(runs.count) runs: \($0.key)" }
        }

        package static func reference(_ value: Swift.String, named: (Swift.String) -> Swift.Bool) -> (repository: Swift.String, reference: Reference?, refused: Swift.String?) {
            let repository = Swift.String(value.prefix { $0 != "@" })
            let ref = value.contains("@") ? Swift.String(value.drop { $0 != "@" }.dropFirst()) : ""
            if value.hasSuffix("@") { return (repository, nil, "no ref after @") }
            guard Self.named(repository) else { return (repository, nil, "not owner/repo") }
            if ref.isEmpty { return (repository, .main, nil) }
            if (7...40).contains(ref.count), ref.allSatisfy(\.isHexDigit), !named(ref) { return (repository, .commit(ref), nil) }
            let refusedCharacters = ref.contains { " ~^:?*[\\".contains($0) || $0.isWhitespace } || ref.contains("..") || ref.hasPrefix("-")
            guard !refusedCharacters else { return (repository, nil, "'\(ref)' is neither a branch, a tag nor a commit of 7 to 40 hex digits") }
            return (repository, .named(ref), nil)
        }

        package static func summary(of plain: Swift.String) -> Swift.String {
            let lines = plain.split(separator: "\n", omittingEmptySubsequences: false).map(Swift.String.init)
            let shown = Swift.Set(lines.filter(Self.marks)).sorted().prefix(30)
            var issues: [Swift.String] = []
            for (index, line) in lines.enumerated() where line.contains("recorded an issue") {
                issues += lines.dropFirst(index).prefix(5).map { Swift.String($0.prefix(400)) }
            }
            let errors = Swift.Set(lines.filter(Self.error).map { Swift.String($0.prefix(300)) }).sorted().suffix(15)
            return (Swift.Array(shown) + ["----- failed expectations -----"] + issues.prefix(60) + ["----- error lines -----"] + Swift.Array(errors))
                .joined(separator: "\n") + "\n"
        }

        static func marks(_ line: Swift.String) -> Swift.Bool {
            if line.hasPrefix("repeat: ") { return true }
            if let said = Self.text(after: "error: ", in: line[...]), ["not found", "could not", "failed to"].contains(where: { said.contains($0) }) { return true }
            if line.contains("Test run with") || line.hasPrefix("lint --fix on ") || line.hasPrefix("clone failed: ") || line.hasPrefix("  fatal: ") { return true }
            if line.hasPrefix("rule codes ci source exit") || line.hasPrefix("rule codes fork surface exit") { return true }
            if let said = Self.text(after: "Executed ", in: line[...]), said.first?.isNumber == true, said.drop(while: \.isNumber).hasPrefix(" tests") { return true }
            let words = line.split(separator: " ", omittingEmptySubsequences: false)
            if words.count == 2, Self.named(Swift.String(words[0])), !words[1].isEmpty, words[1].allSatisfy({ $0.isHexDigit && !$0.isUppercase }) { return true }
            return (line.contains("✘") || line.contains("􀢄")) && line.contains(" Test ") && (line.hasSuffix("failed") || line.contains(" failed") || line.contains(" issue"))
        }

        static func error(_ line: Swift.String) -> Swift.Bool {
            let parts = line.split(separator: "error: ", omittingEmptySubsequences: false)
            return parts.dropLast().contains { $0.last.map { !$0.isLowercase } ?? true }
        }

        package static func errors(of plain: Swift.String, under folder: Swift.String) -> [Swift.String] {
            let lines = plain.split(separator: "\n").map(Swift.String.init).filter { line in
                guard line.hasPrefix("/"), let range = line.firstRange(of: ": error: ") else { return false }
                let place = line[..<range.lowerBound].split(separator: ":")
                return place.count >= 3 && place.suffix(2).allSatisfy { !$0.isEmpty && $0.allSatisfy(\.isNumber) }
            }
            return Swift.Set(lines.map { $0.hasPrefix(folder + "/") ? Swift.String($0.dropFirst(folder.count + 1)) : $0 }).sorted()
        }

        package static func counts(of plain: Swift.String) -> [Swift.String] {
            let lines = plain.split(separator: "\n").map(Swift.String.init)
            let errors = lines.count(where: error)
            var tests: [Swift.String] = []
            for line in lines {
                for marker in ["Test run with ", "Executed "] {
                    guard let said = Self.text(after: marker, in: line[...]) else { continue }
                    let number = said.prefix(while: \.isNumber)
                    guard !number.isEmpty, said.dropFirst(number.count).hasPrefix(" tests") else { continue }
                    tests.append("\(marker)\(number) tests")
                }
            }
            return ["error lines: \(errors)"] + Swift.Set(tests).sorted().prefix(5)
        }
    }

    extension Fleet.Application.Sweep.Macos {
        package mutating func run() async throws(Fleet::Fleet.Error) {
            guard Self.tasks.contains(task) else {
                Console.Output.error("rule codes sweep macos: --task is one of \(Self.tasks.joined(separator: ", "))\n")
                Process.Exit.normal(2)
            }
            var status: Swift.Int32 = 2
            do throws(Fleet::Fleet.Error) {
                status = try await go()
            } catch {
                Console.Output.error("rule codes sweep macos: \(error)\n")
            }
            Process.Exit.normal(status)
        }

        private mutating func go() async throws(Fleet::Fleet.Error) -> Swift.Int32 {
            if only.isEmpty, let event = Environment.read("GITHUB_EVENT_PATH"), !event.isEmpty {
                only = Swift.String(try Fleet.Application.Sweep.read(event)["inputs"]["only"])
            }
            if work.isEmpty { work = "\(Environment.read("RUNNER_TEMP") ?? ".")/w" }
            work = try Fleet.Application.Sweep.Part.absolute(work)
            let found = "\(work)/out"
            try Fleet.Application.Compose.make(found)
            try Fleet.Application.Compose.make("\(work)/src")
            try Fleet.Application.Compose.make("\(work)/logs")
            let hidden = await privacy()
            var log = Log(work: work, limit: .seconds(4500))
            if !hidden, task == "pkg" { log.into = into }
            let status = try await perform(&log, found: found)
            let plain = Fleet::Fleet.Composition.Log.plain(log.text)
            try Fleet.Application.Compose.write(plain, at: "\(work)/log.txt")
            let runID = Environment.read("GITHUB_RUN_ID") ?? ""
            guard !hidden else {
                print("===== SUMMARY (\(task), run \(runID), exit \(status); a private repository: counts only) =====")
                print(Self.counts(of: plain).joined(separator: "\n"))
                return status
            }
            guard !into.isEmpty else { return status }
            try Fleet.Application.Compose.make(into)
            for entry in try Fleet.Application.Sweep.Graph.entries(of: found) {
                try Fleet.Application.Compose.write(try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(found)/\(entry)")), at: "\(into)/\(entry)")
            }
            if task == "pkg" {
                let lines = plain.split(separator: "\n", omittingEmptySubsequences: false)
                try Fleet.Application.Compose.write(lines.suffix(400).joined(separator: "\n"), at: "\(into)/log-tail.txt")
            } else {
                try Fleet.Application.Compose.write(plain, at: "\(into)/log.txt")
            }
            let errors = status == 0 ? [] : Self.errors(of: plain, under: "\(work)/src")
            if !errors.isEmpty { try Fleet.Application.Compose.write(errors.joined(separator: "\n") + "\n", at: "\(into)/errors.txt") }
            let summary = "===== SUMMARY (\(task) \(only), exit \(status)) =====\n" + Self.summary(of: plain)
            print(summary, terminator: "")
            try Fleet.Application.Compose.write(summary, at: "\(into)/summary.txt")
            return status
        }

        private func privacy() async -> Swift.Bool {
            var hidden = false
            for repository in Self.repositories(only) {
                let read = await Self.spawn([
                    "/usr/bin/env", "-u", "GIT_CONFIG_COUNT", "GIT_CONFIG_GLOBAL=/dev/null", "GIT_TERMINAL_PROMPT=0",
                    "git", "ls-remote", "-q", "https://github.com/\(repository)", "HEAD",
                ])
                guard read.code != 0 else { continue }
                hidden = true
                print("::add-mask::\(repository)")
            }
            guard hidden, let file = Environment.read("GITHUB_ENV"), !file.isEmpty else { return hidden }
            do throws(Fleet::Fleet.Error) {
                let path = try Fleet.Application.Compose.path(file)
                let earlier = File.System.Stat.exists(at: path) ? try Fleet::Fleet.Composition.text(at: path) : ""
                try Fleet.Application.Compose.write(earlier + "PRIVATE=1\n", at: file)
            } catch {
                Console.Output.error("rule codes sweep macos: GITHUB_ENV: \(error)\n")
            }
            return hidden
        }

        private func inputs(of folder: Swift.String, arguments: [Swift.String]) async throws(Fleet::Fleet.Error) -> Swift.String? {
            var lines = ["arguments: \(arguments.joined(separator: " "))"]
            for program in [["git", "rev-parse", "HEAD"], ["swift", "--version"], ["sw_vers"]] {
                let read = await Self.spawn(["/usr/bin/env"] + program, in: folder)
                guard read.code == 0 else { return nil }
                lines.append(read.out)
            }
            let resolved = try Fleet.Application.Compose.path("\(folder)/Package.resolved")
            if File.System.Stat.exists(at: resolved) { lines.append(try Fleet::Fleet.Composition.text(at: resolved)) }
            return lines.joined(separator: "\n")
        }

        package static func earlier(
            _ inputs: Swift.String,
            beside into: Swift.String
        ) throws(Fleet::Fleet.Error) -> (run: Swift.String, status: Swift.Int32, summary: Swift.String)? {
            guard let slash = into.lastIndex(of: "/") else { return nil }
            let results = Swift.String(into[..<slash])
            guard File(try Fleet.Application.Compose.path(results)).stat.isDirectory else { return nil }
            let runs = try Fleet.Application.Sweep.Graph.entries(of: results).sorted {
                (Swift.Int($0.prefix(while: \.isNumber)) ?? 0, $0) > (Swift.Int($1.prefix(while: \.isNumber)) ?? 0, $1)
            }
            for run in runs {
                let kept = try Fleet.Application.Compose.path("\(results)/\(run)/inputs.txt")
                let summary = try Fleet.Application.Compose.path("\(results)/\(run)/summary.txt")
                guard File.System.Stat.exists(at: kept), File.System.Stat.exists(at: summary), try Fleet::Fleet.Composition.text(at: kept) == inputs else { continue }
                let text = try Fleet::Fleet.Composition.text(at: summary)
                guard let exit = text.firstRange(of: ", exit "), let status = Swift.Int32(text[exit.upperBound...].prefix(while: \.isNumber)) else { continue }
                return ("results/\(run)", status, text)
            }
            return nil
        }

        private func perform(_ log: inout Log, found: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.Int32 {
            let rule = try Fleet.Application.Sweep.Lint.program(self.rule)
            if task == "rule-source" || task == "fork-surface" {
                try Fleet.Application.Compose.write("\(Fleet::Fleet.Policy.current.binary.repository) \(built.prefix(7))\n", at: "\(found)/rule.txt")
            }
            switch task {
            case "probe":
                var status: Swift.Int32 = 0
                for program in [["sw_vers"], ["xcodebuild", "-version"], ["swift", "--version"], ["sysctl", "-n", "hw.ncpu", "hw.memsize"], ["df", "-h", work]] {
                    let code = try await log.run(program)
                    if code != 0 { status = code }
                }
                return status

            case "pkg":
                let test = Self.test(only)
                let name = Swift.String(test.value.prefix { $0 != "@" }.drop { $0 != "/" }.dropFirst())
                let folder = "\(work)/src/\(name)"
                guard try await clone(test.value, into: folder, &log) else { return 2 }
                let update = try await log.run(["swift", "package", "update"], in: folder)
                guard update == 0 else { return update }
                let inputs = try await inputs(of: folder, arguments: test.arguments)
                if !only.contains("--repeat"), let inputs, let earlier = try Self.earlier(inputs, beside: into) {
                    log.say("reused: \(earlier.run) measured exactly these inputs (commit, arguments, resolved packages, toolchain); --repeat 1 measures again")
                    log.say(earlier.summary)
                    return earlier.status
                }
                let program = ["env", "-u", "MACOS_READ_RULE_CODES", "-u", "MACOS_READ_RULE_WORKS", "swift", "test"]
                let first = try await log.run(program + test.arguments, in: folder)
                let started = Fleet::Fleet.Composition.Log.plain(log.text)
                if let inputs, Self.ran(started) { try Fleet.Application.Compose.write(inputs, at: "\(found)/inputs.txt") }
                let count = test.runs
                guard count > 1, Self.ran(started) else { return first }
                var runs = [(code: first, output: started)]
                for index in 2...count {
                    let next = try await log.output(of: program + ["--skip-build"] + test.arguments, in: folder)
                    let output = Fleet::Fleet.Composition.Log.plain(next.text)
                    log.say("repeat: run \(index) of \(count), exit \(next.code)")
                    if next.code != 0 { log.say(output) }
                    runs.append((next.code, output))
                }
                log.say(Self.tally(runs).joined(separator: "\n"))
                return runs.first { $0.code != 0 }?.code ?? 0

            case "rule-source":
                let words = only.split(separator: " ").map(Swift.String.init)
                let value = words.count > 1 ? "\(words[0])@\(words[1])" : (words.first ?? "")
                let repository = Swift.String(value.prefix { $0 != "@" })
                guard !repository.isEmpty else {
                    log.say("rule-source needs only=owner/repo[@ref]")
                    return 2
                }
                let folder = "\(work)/src/\(repository.drop { $0 != "/" }.dropFirst())"
                guard try await clone(value, into: folder, &log) else { return 2 }
                let revision = await Self.spawn(["/usr/bin/env", "git", "-C", folder, "rev-parse", "HEAD"]).out.filter { !$0.isWhitespace }
                let selected = await Self.spawn(["/usr/bin/env", "xcode-select", "-p"]).out.filter { $0 != "\n" }
                let xcode = Swift.String(selected.split(separator: "/", omittingEmptySubsequences: false).dropLast(2).joined(separator: "/"))
                log.say("xcode: \(xcode)")
                let lint = await Self.spawn([
                    rule, "codes", "ci", "--", "source", "--exit-policy", "strict", "--repository", repository, "--revision", revision,
                    "--root", folder, "--xcode-application", xcode,
                ])
                try Fleet.Application.Compose.write(lint.out, at: "\(found)/report.json")
                try Fleet.Application.Compose.write(lint.err, at: "\(found)/stderr.txt")
                log.say(lint.err)
                log.say("rule codes ci source exit \(lint.code)")
                return lint.code

            default:
                let values = only.split(separator: " ").map(Swift.String.init)
                guard !values.isEmpty else {
                    log.say("fork-surface needs only=owner/repo [owner/repo ...]")
                    return 2
                }
                var forks: [(value: Swift.String, folder: Swift.String)] = []
                for value in values {
                    let name = Swift.String(value.prefix { $0 != "@" }.drop { $0 != "/" }.dropFirst())
                    let folder = "\(work)/src/\(name)"
                    guard try await clone(value, into: folder, &log) else { return 2 }
                    forks.append((value, folder))
                }
                return try await Self.surface(of: forks, rule: rule, work: work, found: found, &log) { await Self.spawn($0, in: $1) }
            }
        }

        static func surface(
            of forks: [(value: Swift.String, folder: Swift.String)],
            rule: Swift.String,
            work: Swift.String,
            found: Swift.String,
            _ log: inout Log,
            spawn: ([Swift.String], Swift.String?) async -> (code: Swift.Int32, out: Swift.String, err: Swift.String)
        ) async throws(Fleet::Fleet.Error) -> Swift.Int32 {
            try Fleet.Application.Compose.make("\(work)/lint")
            var copies: [(value: Swift.String, name: Swift.String, folder: Swift.String)] = []
            for fork in forks {
                let name = Swift.String(fork.folder.split(separator: "/").last ?? "")
                let copy = "\(work)/lint/\(name)"
                Fleet.Application.Sweep.remove(copy)
                let copied = await spawn(["/bin/cp", "-R", fork.folder, copy], nil)
                if copied.code == 0 {
                    copies.append((fork.value, name, copy))
                } else {
                    log.say("lint --fix on \(fork.value): not run, the checkout could not be copied: \(copied.err)")
                }
            }
            let surface = await spawn(
                [rule, "codes", "fork", "surface", "--work", "\(work)/surface", "--output", "\(found)/surface.jsonl"] + forks.map(\.folder),
                nil
            )
            try Fleet.Application.Compose.write(surface.out + surface.err, at: "\(found)/surface.txt")
            log.say(surface.out + surface.err)
            log.say("rule codes fork surface exit \(surface.code)")
            for copy in copies {
                let lint = await spawn([rule, "codes", "lint", "--fix"], copy.folder)
                let changed = await spawn(["/usr/bin/env", "git", "-C", copy.folder, "status", "--short"], nil).out.split(separator: "\n").count
                log.say("lint --fix on \(copy.value): exit \(lint.code), \(changed) files changed in a copy")
                do throws(Fleet::Fleet.Error) {
                    try Fleet.Application.Compose.write(lint.out + lint.err, at: "\(found)/lint-\(copy.name).txt")
                } catch {
                    log.say("lint --fix on \(copy.value): its output was not kept: \(error)")
                }
            }
            return surface.code
        }

        private func clone(_ value: Swift.String, into folder: Swift.String, _ log: inout Log) async throws(Fleet::Fleet.Error) -> Swift.Bool {
            let address = "https://github.com/\(value.prefix { $0 != "@" })"
            var named = false
            if case .commit(let commit) = Self.reference(value, named: { _ in false }).reference {
                named = await Self.spawn(["/usr/bin/env", "git", "ls-remote", "--exit-code", "--heads", "--tags", address, commit]).code == 0
            }
            let decided = Self.reference(value) { _ in named }
            guard let reference = decided.reference else {
                log.say("clone failed: \(value): \(decided.refused ?? "")")
                return false
            }
            Fleet.Application.Sweep.remove(folder)
            let git = ["/usr/bin/env", "git"]
            let clone = git + ["clone", "--quiet", "--filter=blob:none"]
            var steps: [(program: [Swift.String], failure: Swift.String)] = []
            switch reference {
            case .main:
                steps = [(clone + [address, folder], "git clone")]

            case .named(let ref):
                steps = [(clone + ["--branch", ref, address, folder], "git clone --branch \(ref)")]

            case .commit:
                steps = [(clone + ["--no-checkout", address, folder], "git clone")]
            }
            if case .commit(let commit) = reference {
                let fetch = (git + ["-C", folder, "fetch", "--quiet", "origin", commit], "commit \(commit) is not in \(decided.repository)")
                let checkout = (git + ["-C", folder, "checkout", "--quiet", "--detach", commit], "git checkout \(commit)")
                guard try await follow(steps, value, &log) else { return false }
                let present = await Self.spawn(git + ["-C", folder, "cat-file", "-e", "\(commit)^{commit}"]).code == 0
                steps = present ? [checkout] : [fetch, checkout]
            }
            guard try await follow(steps, value, &log) else { return false }
            let short = await Self.spawn(git + ["-C", folder, "rev-parse", "--short", "HEAD"]).out.filter { !$0.isWhitespace }
            log.say("\(decided.repository) \(short)")
            return true
        }

        private func follow(_ steps: [(program: [Swift.String], failure: Swift.String)], _ value: Swift.String, _ log: inout Log) async throws(Fleet::Fleet.Error) -> Swift.Bool {
            for step in steps {
                let ran = await Self.spawn(step.program)
                guard ran.code == 0 else {
                    log.say("clone failed: \(value): \(step.failure)")
                    log.say((ran.out + ran.err).split(separator: "\n").map { "  \($0)" }.joined(separator: "\n"))
                    return false
                }
            }
            return true
        }

        static func spawn(_ program: [Swift.String], in directory: Swift.String? = nil) async -> (code: Swift.Int32, out: Swift.String, err: Swift.String) {
            guard let executable = program.first else { return (-1, "", "no program is named") }
            do throws(Fleet::Fleet.Error) {
                let path = try directory.map { (text: Swift.String) throws(Fleet::Fleet.Error) in try Fleet.Application.Compose.path(text) }
                return try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                    let output: Process.Output
                    do throws(Process.Error) {
                        output = try Process.Spawn.run(
                            .init(executable: executable, arguments: Swift.Array(program.dropFirst()), stdout: .pipe, stderr: .pipe, directory: path)
                        )
                    } catch {
                        throw .process("cannot run \(executable): \(error)")
                    }
                    let code: Swift.Int32 = if case .exited(let value) = output.status { Swift.Int32(value) } else { -1 }
                    return (code, Swift.String(decoding: output.stdout ?? [], as: Swift.UTF8.self), Swift.String(decoding: output.stderr ?? [], as: Swift.UTF8.self))
                }
            } catch {
                return (-1, "", "\(error)")
            }
        }
    }
#endif
