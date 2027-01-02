#if Command
    package import Git
    internal import JSON
    package import Fleet
    package import Fleet_Composition
    package import Sweep
    package import Version

    extension Fleet.Sweep {
        package enum Reports {}
    }

    extension Fleet.Sweep.Reports {
        package static func interface(name: Swift.String, owner: Swift.String, sha: Git.Object.ID, status: Swift.Int, error: Swift.String) -> Sweep::Sweep.Check {
            let said = last(error)
            guard status == 0 else {
                let why = said.isEmpty ? "census interface ended with \(status)" : said
                return line(name: name, owner: owner, sha: sha, state: .notrun, detail: why)
            }
            return line(name: name, owner: owner, sha: sha, state: .green, detail: said.isEmpty ? "the interface is read" : said)
        }

        package static func readme(
            rule: Swift.String,
            repository: Fleet.Repository.Slug,
            interface: Swift.String?,
            checking: Swift.Bool = true
        ) -> [Swift.String] {
            [rule, "codes", "readme", "--repository", repository.description] + (checking ? ["--check", "--json"] : []) + (interface.map { ["--interface", $0] } ?? [])
        }

        package static func release(rule: Swift.String, repository: Fleet.Repository.Slug, version: Version.Semantic) -> [Swift.String] {
            [rule, "codes", "readme", "--repository", repository.description, "--released", "\(version)"]
        }

        package static func writes(_ readme: Sweep::Sweep.Readme, output: Swift.String) -> Swift.Bool {
            guard readme.check.state == .red, let checked = Fleet.Sweep.Checks.objects(output).last else { return false }
            return Fleet.Sweep.count(checked["README-HANDWRITTEN"]) == 0
        }

        package static func renews(_ readme: Sweep::Sweep.Readme, output: Swift.String) -> Swift.Bool {
            readme.check.state == .red && readme.check.owner != Fleet.forks && !writes(readme, output: output)
        }

        package static func readme(_ readme: Sweep::Sweep.Readme, renewed outcome: Fleet.Sweep.Harness.Push.Outcome) -> Sweep::Sweep.Readme {
            let told =
                switch outcome {
                case .pushed(let commit): "the generator's lines are renewed, as \(commit.description.prefix(9))"
                case .moved(let reason), .refused(let reason): "the generator's lines are not renewed: \(reason)"
                }
            var after = readme
            let ending = Swift.String("; \(told)".prefix(300))
            after.check.detail = Swift.String(readme.check.detail.prefix(Swift.max(300 - ending.count, 0))) + ending
            return after
        }

        package static func readme(_ readme: Sweep::Sweep.Readme, read interface: Sweep::Sweep.State) -> Sweep::Sweep.Readme {
            guard readme.check.state == .red, readme.check.owner != Fleet.forks, interface != .green else { return readme }
            var unread = readme
            unread.check.state = .notrun
            unread.check.detail = Fleet.Sweep.Checks.unread
            unread.findings = nil
            return unread
        }

        package static func readme(_ readme: Sweep::Sweep.Readme, without token: Swift.String) -> Sweep::Sweep.Readme {
            var held = readme
            held.check.state = .notrun
            held.check.detail = "the README is owed: \(token) is not set, so nothing pushes to \(readme.check.owner)"
            held.findings = nil
            return held
        }

        package static func readme(_ readme: Sweep::Sweep.Readme, after outcome: Fleet.Sweep.Harness.Push.Outcome) -> Sweep::Sweep.Readme {
            var after = readme
            let told: Swift.String
            switch outcome {
            case .pushed(let commit):
                after.check.state = .notrun
                after.check.owed = .written
                told = "the generator wrote the README again, as \(commit.description.prefix(9)); the next sweep judges it"

            case .moved(let reason):
                after.check.state = .notrun
                after.check.owed = .moved
                told = "the README of the new head is owed: \(reason)"

            case .refused(let reason):
                told = "\(readme.check.detail); the generated README was not taken: \(reason)"
            }
            after.check.detail = Swift.String(told.prefix(300))
            if after.check.state == .notrun { after.findings = nil }
            return after
        }

        package static func coverage(name: Swift.String, owner: Swift.String, sha: Git.Object.ID, status: Swift.Int, output: Swift.String, error: Swift.String) -> Sweep::Sweep.Check {
            guard let (package, state) = package(in: output, status: status) else {
                return line(name: name, owner: owner, sha: sha, state: .notrun, detail: why(error, "rule codes coverage --json", status))
            }
            let functions = Fleet.Sweep.count(package["functions"])
            let never = Fleet.Sweep.count(package["never executed"])
            let lines = Fleet.Sweep.count(package["lines"])
            let executed = Fleet.Sweep.count(package["lines executed"])
            if state == .red, functions == 0, Swift.Bool(package["tests passed"]) == false {
                return line(name: name, owner: owner, sha: sha, state: .notrun, detail: Fleet.Sweep.Reason(log: error).error ?? why(error, "rule codes coverage --json", status))
            }
            let detail =
                state == .empty
                ? "no public function"
                : "\(never) of \(functions) functions never ran; \(executed) of \(lines) lines ran"
            let failed = Swift.Bool(package["tests passed"]) == false ? "the tests failed\(failure(in: error).map { ": \($0)" } ?? ""); " : ""
            return line(name: name, owner: owner, sha: sha, state: state, detail: failed + detail)
        }

        static func failure(in log: Swift.String) -> Swift.String? {
            let reason = Fleet.Sweep.Reason(log: log)
            let first = reason.error ?? reason.trap ?? reason.issues.first ?? reason.failed.first
            let last = log.split(whereSeparator: \.isNewline).last { !$0.allSatisfy(\.isWhitespace) }.map(Swift.String.init)
            return (first ?? last).map { Fleet.Sweep.Reason.cut($0, 200) }
        }

        package static func conformances(name: Swift.String, owner: Swift.String, sha: Git.Object.ID, status: Swift.Int, output: Swift.String, error: Swift.String) -> Sweep::Sweep.Check {
            guard let (package, state) = package(in: output, status: status) else {
                return line(name: name, owner: owner, sha: sha, state: .notrun, detail: why(error, "rule codes conformances --json", status))
            }
            let types = Fleet.Sweep.count(package["types"])
            let missing = Fleet.Sweep.count(package["possible and missing"])
            let redundant = Fleet.Sweep.count(package["declared and inferred"])
            let unknown = Fleet.Sweep.count(package["unknown"])
            let detail =
                state == .empty
                ? "no public value type"
                : "\(types) types: \(missing) possible and missing, \(redundant) declared and inferred, \(unknown) not asked"
            return line(name: name, owner: owner, sha: sha, state: state, detail: detail)
        }

        package static func laws(
            name: Swift.String,
            owner: Swift.String,
            sha: Git.Object.ID,
            status: Swift.Int,
            output: Swift.String,
            error: Swift.String,
            passed: Swift.Bool = true
        ) -> Sweep::Sweep.Check {
            guard let (package, state) = package(in: output, status: status) else {
                return line(name: name, owner: owner, sha: sha, state: .notrun, detail: why(error, "rule codes laws --json", status))
            }
            let never = Fleet.Sweep.count(package["never executed"])
            guard passed || never == 0 else {
                return line(name: name, owner: owner, sha: sha, state: .notrun, detail: "the tests failed, so which laws they run is not known")
            }
            let unjudged = Fleet.Sweep.count(package["not judged"])
            let excluded = unjudged == 0 ? "" : "; \(unjudged) protocols not judged"
            guard state != .empty else {
                return line(name: name, owner: owner, sha: sha, state: state, detail: "no public protocol to judge\(excluded)")
            }
            let lawless = Fleet.Sweep.count(package["without laws"])
            let counts =
                "\(lawless) of \(Fleet.Sweep.count(package["protocols"])) protocols have no law function; \(never) of \(Fleet.Sweep.count(package["laws"])) law functions never ran\(excluded)"
            return line(name: name, owner: owner, sha: sha, state: state, detail: listed(findings(in: output), after: counts, by: ", "), limit: 1000)
        }

        package static func standard(name: Swift.String, owner: Swift.String, sha: Git.Object.ID, status: Swift.Int, output: Swift.String, error: Swift.String) -> Sweep::Sweep.Check {
            let said = Fleet.Sweep.Checks.objects(output)
            if status == 0, let last = said.last, Swift.String(last["state"]) == "not judged" {
                return line(
                    name: name,
                    owner: owner,
                    sha: sha,
                    state: .empty,
                    detail: "the text of the document of \(Swift.String(last["document"])) cannot be read"
                )
            }
            guard status <= 1, let total = said.last, let state = Sweep::Sweep.State(rawValue: Swift.String(total["state"])), [.green, .red].contains(state) else {
                return line(name: name, owner: owner, sha: sha, state: .notrun, detail: why(error, "rule codes standard --json", status))
            }
            func count(_ key: Swift.String) -> Swift.Int { Fleet.Sweep.count(total[key]) }
            let counts =
                "\(Swift.String(total["document"])): \(count("clauses")) parts, \(count("shown")) shown, \(count("left out")) left out, \(count("not done yet")) not done yet"
            let found = said.map { Swift.String($0["finding"]) }.filter { !$0.isEmpty }
            return line(name: name, owner: owner, sha: sha, state: state, detail: listed(found, after: counts, by: "; "), limit: 1000)
        }

        static func listed(_ found: [Swift.String], after counts: Swift.String, by separator: Swift.String) -> Swift.String {
            var detail = counts
            for (index, finding) in found.enumerated() {
                guard detail.count + finding.count <= 950 else {
                    detail += "; and \(found.count - index) more"
                    break
                }
                detail += (index == 0 ? ": " : separator) + finding
            }
            return detail
        }

        static func findings(in output: Swift.String) -> [Swift.String] {
            output.split(separator: "\n").compactMap { text in
                guard text.contains("\"without laws\"") || text.contains("\"never executed\"") else { return nil }
                let parsed: JSON
                do { parsed = try JSON.parse(Swift.String(text)) } catch { return nil }
                let subject = Swift.String(parsed["protocol"])
                let named = subject.isEmpty ? Swift.String(parsed["law"]) : subject
                guard !named.isEmpty else { return nil }
                return "\(named) (\(Swift.String(parsed["file"])))"
            }
        }

        package static func passed(_ output: Swift.String, status: Swift.Int) -> Swift.Bool {
            package(in: output, status: status).map { Swift.Bool($0.0["tests passed"]) != false } == true
        }

        package static func tested(_ names: [Swift.String], in nodes: [Fleet.Composition.Plan.Node]) -> Swift.Set<Swift.String> {
            var dependencies: [Swift.String: [Swift.String]] = [:]
            for node in nodes { dependencies[node.name] = node.dependencies }
            var tested: Swift.Set<Swift.String> = []
            var next = names
            while let name = next.popLast() {
                guard tested.insert(name).inserted else { continue }
                next += dependencies[name] ?? []
            }
            return tested
        }

        package static func notrun(name: Swift.String, owner: Swift.String, sha: Git.Object.ID, detail: Swift.String) -> Sweep::Sweep.Check {
            line(name: name, owner: owner, sha: sha, state: .notrun, detail: detail)
        }

        static func package(in output: Swift.String, status: Swift.Int) -> (JSON, Sweep::Sweep.State)? {
            guard status <= 1 else { return nil }
            for text in output.split(separator: "\n").reversed() where text.hasPrefix("{") {
                let parsed: JSON
                do { parsed = try JSON.parse(Swift.String(text)) } catch { continue }
                guard !Swift.String(parsed["package"]).isEmpty else { continue }
                guard let state = Sweep::Sweep.State(rawValue: Swift.String(parsed["state"])), [.green, .red, .excepted, .empty].contains(state) else { return nil }
                return (parsed, state)
            }
            return nil
        }

        package static func outside(_ target: Swift.String) -> Swift.String {
            "rule codes coverage: \(target)\(unheld)"
        }

        static let unheld = " is not measured: it is no library target"

        static func why(_ error: Swift.String, _ command: Swift.String, _ status: Swift.Int) -> Swift.String {
            let ran = error.split(separator: "\n").filter { !$0.hasSuffix(unheld) }.joined(separator: "\n")
            let said = Fleet.Sweep.Checks.first(ran)
            return said.isEmpty ? "\(command) ended with \(status)" : said
        }

        static func line(name: Swift.String, owner: Swift.String, sha: Git.Object.ID, state: Sweep::Sweep.State, detail: Swift.String, limit: Swift.Int = 300) -> Sweep::Sweep.Check {
            .init(name: name, owner: owner, sha: sha, state: state, detail: Swift.String(Fleet.Sweep.first(limit, of: detail)))
        }

        static func last(_ text: Swift.String) -> Swift.String {
            let line = text.split(separator: "\n").last { !$0.allSatisfy(\.isWhitespace) }.map(Swift.String.init) ?? ""
            return Swift.String(line.prefix(300))
        }
    }
#endif
