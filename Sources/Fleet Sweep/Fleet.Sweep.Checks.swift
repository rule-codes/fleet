#if Command
    internal import Cardinal
    package import Git
    package import JSON
    package import Fleet
    internal import Fleet_Counted
    package import Sweep

    extension Fleet.Sweep {
        package enum Checks {}
    }

    extension Fleet.Sweep.Checks {
        package static func allocations(name: Swift.String, owner: Swift.String, sha: Git.Object.ID, status: Swift.Int, output: Swift.String, error: Swift.String) -> Sweep::Sweep.Allocations {
            var lines: [Sweep::Sweep.Allocations.Line] = []
            var package: JSON = .null
            func line(_ state: Sweep::Sweep.State, _ detail: Swift.String, tally: (over: Cardinal, remaining: Cardinal, failed: Cardinal)? = nil) -> Sweep::Sweep.Allocations {
                .init(
                    name: name,
                    owner: owner,
                    sha: sha,
                    state: state,
                    detail: Swift.String(detail.prefix(300)),
                    over: tally?.over,
                    remaining: tally?.remaining,
                    failed: tally?.failed,
                    lines: lines
                )
            }
            for text in output.split(separator: "\n") where text.hasPrefix("{") {
                let said: JSON
                do { said = try JSON.parse(Swift.String(text)) } catch { continue }
                guard Swift.String(said["package"]).isEmpty else {
                    package = said
                    continue
                }
                guard Swift.String(said["state"] as JSON?) != "reason that does not count" else { continue }
                do throws(JSON.Error) {
                    lines.append(try .init(json: said))
                } catch {
                    return line(.notrun, "a line of rule codes allocations --count is not one of its kinds: \(error)")
                }
            }
            guard let said = Sweep::Sweep.State(rawValue: Swift.String(package["state"])), said != .offplatform, status <= 1 || (status == 2 && said == .notrun) else {
                return line(.notrun, first(error).isEmpty ? "rule codes allocations --count ended with \(status)" : first(error))
            }
            let causes = Causes(lines)
            let counted = Swift.Int(package["counted"]) ?? 0
            let over = Swift.Int(package["over"]) ?? 0
            let absent = Swift.Int(package["absent"]) ?? 0
            let summary =
                "\(counted) calls counted, \(over) over, \(causes.hand.count) to count by hand, \(causes.failed) the tool failed on"
                + (causes.written > 0 ? ", \(causes.written) with a hand-written call and no count" : "")
                + (causes.uncounted > 0 ? ", \(causes.uncounted) not counted without a recorded reason" : "")
                + (causes.recorded > 0 ? ", \(causes.recorded) with a recorded reason" : "")
                + (absent > 0 ? ", \(absent) not on the platform of the count" : "")
                + (Swift.String(package["compared"]).isEmpty ? "" : "; \(Swift.String(package["compared"]))")
            var detail: Swift.String
            switch (said, absent) {
            case (.empty, _) where causes.recorded > 0: detail = "no public call the tool can count; " + summary
            case (.empty, 0): detail = "no public call"
            case (.empty, _): detail = "no public call on the platform of the count, \(absent) on others"
            case (.notbuilt, _): detail = first(error)
            case (.notrun, _): detail = first(error).isEmpty ? summary : first(error)
            default: detail = summary
            }
            if said == .red {
                if causes.failed > 0 { detail += " (\(causes.text))" }
                if !first(error).isEmpty { detail += "; \(first(error))" }
            }
            return line(said, detail, tally: (over: Cardinal(UInt(clamping: over)), remaining: Cardinal(UInt(clamping: causes.hand.count)), failed: Cardinal(UInt(clamping: causes.failed))))
        }

        package static func offplatform(name: Swift.String, owner: Swift.String, sha: Git.Object.ID, platforms: [Swift.String], os: Swift.String) -> Sweep::Sweep.Allocations? {
            let platform = os == "linux" ? "linux" : "apple"
            guard !platforms.isEmpty, !platforms.contains(platform) else { return nil }
            let detail = "its inventory row names platforms \(platforms.joined(separator: ",")), not \(platform)"
            return .init(name: name, owner: owner, sha: sha, state: .offplatform, detail: Swift.String(detail.prefix(300)), lines: [])
        }

        package static func stated(in row: Fleet.Inventory.Row?) -> [Swift.String] {
            guard let row else { return [] }
            let fields = [("readme", row.readme), ("class", row.kind), ("matches", row.matches), ("baseline", row.baseline)]
            return fields.compactMap { field, value in
                value.map { "\(field):\($0.split(whereSeparator: \.isWhitespace).joined(separator: "_"))" }
            }
        }

        package static func validate(name: Swift.String, owner: Swift.String, sha: Git.Object.ID, status: Swift.Int, output: Swift.String) -> Sweep::Sweep.Check {
            let state: Sweep::Sweep.State =
                switch status {
                case 0: .green
                case 1: .red
                default: .notrun
                }
            let detail = first(output).isEmpty && state == .notrun ? "rule codes ci -- package validate ended with \(status)" : first(output)
            return .init(name: name, owner: owner, sha: sha, state: state, detail: detail)
        }

        package static func hops(
            name: Swift.String,
            owner: Swift.String,
            sha: Git.Object.ID,
            key: Swift.String = "",
            status: Swift.Int,
            output: Swift.String,
            error: Swift.String
        ) -> Sweep::Sweep.Hops {
            guard let counts = counts(Sweep::Sweep.Hops.Counts.self, in: objects(output), of: name, status: status) else {
                let why = first(error).isEmpty ? "rule codes hops --json ended with \(status)" : first(error)
                return .init(check: .init(name: name, owner: owner, sha: sha, state: .notrun, detail: why), key: key)
            }
            let detail = "\(counts.switches) of \(counts.functions) functions can change executor"
            return .init(check: .init(name: name, owner: owner, sha: sha, state: .green, detail: detail), key: key, counts: counts)
        }

        package static func hidden(
            name: Swift.String,
            owner: Swift.String,
            sha: Git.Object.ID,
            key: Swift.String = "",
            status: Swift.Int,
            output: Swift.String,
            error: Swift.String
        ) -> Sweep::Sweep.Hidden {
            let objects = objects(output)
            guard let counts = counts(Sweep::Sweep.Hidden.Counts.self, in: objects, of: name, status: status) else {
                let why = first(error).isEmpty ? "rule codes hidden --json ended with \(status)" : first(error)
                return .init(check: .init(name: name, owner: owner, sha: sha, state: .notrun, detail: why), key: key)
            }
            var entries: [Sweep::Sweep.Hidden.Entry] = []
            for object in objects where !Swift.String(object["function"]).isEmpty {
                do throws(JSON.Error) { entries.append(try .init(json: object)) } catch {
                    return .init(check: .init(name: name, owner: owner, sha: sha, state: .notrun, detail: "a function of rule codes hidden --json is not read: \(error)"), key: key)
                }
            }
            let detail = "\(counts.hidden) of \(counts.functions) functions read state they are not given, \(counts.unknown) could not be followed"
            return .init(check: .init(name: name, owner: owner, sha: sha, state: .green, detail: detail), key: key, counts: counts, entries: entries)
        }

        package static func secrets(
            name: Swift.String,
            owner: Swift.String,
            sha: Git.Object.ID,
            status: Swift.Int,
            output: Swift.String,
            error: Swift.String
        ) -> Sweep::Sweep.Check {
            func said(_ state: Sweep::Sweep.State, _ detail: Swift.String) -> Sweep::Sweep.Check {
                .init(name: name, owner: owner, sha: sha, state: state, detail: detail)
            }
            let counts = objects(output).first { Swift.String($0["package"]) == name }
            guard status <= 1, let counts, let marked = Swift.Int(counts["marked"]) else {
                return said(.notrun, first(error).isEmpty ? "rule codes secrets --json ended with \(status)" : first(error))
            }
            guard marked > 0 else { return said(.empty, "no function takes a secret") }
            let leaks = Swift.Int(counts["leaks"]) ?? 0
            let unknown = Swift.Int(counts["unknown"]) ?? 0
            return said(status == 1 ? .red : .green, "\(marked) functions take a secret: \(leaks) steps depend on it, \(unknown) unknown")
        }

        package static func places(
            of method: Fleet.Sweep.Method,
            name: Swift.String,
            owner: Swift.String,
            sha: Git.Object.ID,
            status: Swift.Int,
            output: Swift.String,
            error: Swift.String
        ) -> Sweep::Sweep.Check {
            let objects = objects(output)
            let places = objects.filter { Swift.String($0["state"]) == "place" && Swift.String($0["check"]) == method.rawValue }
            guard status == 0, let totals = objects.last, let counted = Swift.Int(totals["places"]), counted == places.count, let reasons = Swift.Int(totals["reasons that count"])
            else {
                return .init(name: name, owner: owner, sha: sha, state: .notrun, detail: first(error).isEmpty ? "rule codes \(method.rawValue) --json ended with \(status)" : first(error))
            }
            let open = ["finding", "undecided", "unreasoned"]
            let left = places.filter { open.contains(Swift.String($0["list"])) }
            var lists: [Swift.String] = []
            for list in open + ["stated", "harmless", "reasoned"] {
                let count = places.count { Swift.String($0["list"]) == list }
                if count > 0 { lists.append("\(count) \(list)") }
            }
            let shown = left.prefix(5).map { "\(Swift.String($0["file"])):\(Swift.Int($0["line"]) ?? 0)" }.joined(separator: ", ")
            let detail =
                "\(left.count) of \(places.count) places left" + (lists.isEmpty ? "" : " (\(lists.joined(separator: ", ")))") + ", \(reasons) reasons that count"
                + (left.isEmpty ? "" : ": \(shown)") + (left.count > 5 ? " and \(left.count - 5) more" : "")
            return .init(name: name, owner: owner, sha: sha, state: left.isEmpty ? .green : .red, detail: detail)
        }

        package static func breaks(
            name: Swift.String,
            owner: Swift.String,
            sha: Git.Object.ID,
            status: Swift.Int,
            output: Swift.String,
            error: Swift.String
        ) -> Sweep::Sweep.Check {
            func said(_ state: Sweep::Sweep.State, _ detail: Swift.String) -> Sweep::Sweep.Check {
                .init(name: name, owner: owner, sha: sha, state: state, detail: detail)
            }
            let objects = objects(output)
            guard status == 0, let counts = objects.last(where: { !$0["breaks"].isNull }), let breaks = Swift.Int(counts["breaks"]) else {
                let why = objects.last { Swift.String($0["state"]) == "unmeasured" }.map { Swift.String($0["reason"]) } ?? error
                let text = why.split(whereSeparator: \.isNewline).joined(separator: " ").prefix(300)
                return said(.notrun, text.isEmpty ? "rule codes break --json ended with \(status)" : Swift.String(text))
            }
            if let left = Swift.Int(counts["not judged yet"]), left > 0 { return said(.notrun, "\(left) of \(breaks) changes are not judged yet") }
            let unmeasured = unbuilt(error)
            guard unmeasured.isEmpty else { return said(.notrun, "the tests are built without the code of \(unmeasured.joined(separator: ", "))") }
            let places = objects.filter { Swift.String($0["state"]) == "place" }
            let open = places.filter { !["answered", "refused"].contains(Swift.String($0["list"])) }
            guard !open.isEmpty else {
                return breaks == 0 ? said(.empty, "no code to break") : said(.green, "a test notices each of \(breaks) changes, and the tests run all the code")
            }
            let unrun = open.count { Swift.String($0["kind"]) == "unrun" }
            let parts = [(open.count - unrun, "of \(breaks) changes noticed by no test"), (unrun, "stretches of code run by no test")]
            let counted = parts.filter { $0.0 > 0 }.map { "\($0.0) \($0.1)" }.joined(separator: ", ")
            var lines: [Swift.String: Swift.Set<Swift.Int>] = [:]
            for place in open { lines[Swift.String(place["file"]), default: []].insert(Swift.Int(place["line"]) ?? 0) }
            let files = lines.sorted { $0.key < $1.key }.map { file, lines in "\(file):\(lines.sorted().map { "\($0)" }.joined(separator: ","))" }
            return said(.red, "\(counted): \(files.joined(separator: "; "))")
        }

        package static func waiting(in output: Swift.String) -> Swift.Int {
            objects(output).last { !$0["breaks"].isNull }.flatMap { Swift.Int($0["not judged yet"]) } ?? 0
        }

        package static func places(in output: Swift.String) -> [JSON] {
            objects(output).filter { Swift.String($0["state"]) == "place" || !$0["breaks"].isNull }
        }

        static func unbuilt(_ error: Swift.String) -> [Swift.String] {
            error.split(separator: "\n").compactMap { line in
                let (lead, end) = ("rule codes break: ", " is not measured: the tests are built without its code")
                guard line.hasPrefix(lead), line.hasSuffix(end) else { return nil }
                return Swift.String(line.dropFirst(lead.count).dropLast(end.count))
            }
        }

        package static func readme(name: Swift.String, owner: Swift.String, sha: Git.Object.ID, status: Swift.Int, output: Swift.String, error: Swift.String) -> Sweep::Sweep.Readme {
            let text = output.split(separator: "\n").last { $0.hasPrefix("{") }.map(Swift.String.init) ?? ""
            let checked: JSON
            do { checked = try JSON.parse(text) } catch { checked = .null }
            let found: Sweep::Sweep.Readme.Findings?
            do {
                found = .init(
                    generated: try Cardinal(json: checked["README-GENERATED"] as JSON),
                    stale: try Cardinal(json: checked["README-INTERFACE-STALE"] as JSON)
                )
            } catch { found = nil }
            guard status <= 1, let findings = found, let said = Sweep::Sweep.State(rawValue: Swift.String(checked["state"])), [.green, .red, .empty].contains(said) else {
                let why = first(error).isEmpty ? "rule codes readme --check ended with \(status)" : first(error)
                return .init(check: .init(name: name, owner: owner, sha: sha, state: .notrun, detail: why))
            }
            guard findings.stale == 0 else {
                return .init(check: .init(name: name, owner: owner, sha: sha, state: .notrun, detail: unread))
            }
            guard said != .empty else {
                return .init(check: .init(name: name, owner: owner, sha: sha, state: .empty, detail: Swift.String(checked["ground"])), findings: findings)
            }
            let parts = findings.generated == .zero ? [] : ["README-GENERATED \(findings.generated)"]
            let handwritten = Swift.String(checked["handwritten"] as JSON?).map { "; the generator does not write \($0)" } ?? ""
            let detail = parts.isEmpty ? "the README is the generated one" : parts.joined(separator: ", ") + handwritten
            return .init(check: .init(name: name, owner: owner, sha: sha, state: said, detail: Swift.String(detail.prefix(300))), findings: findings)
        }

        static let unread = "no interface of this head was read, so its README is not judged"

        package static func notrun(
            name: Swift.String,
            owner: Swift.String,
            sha: Git.Object.ID,
            detail: Swift.String
        ) -> (allocations: Sweep::Sweep.Allocations, validate: Sweep::Sweep.Check, readme: Sweep::Sweep.Readme) {
            let check = Sweep::Sweep.Check(name: name, owner: owner, sha: sha, state: .notrun, detail: detail)
            return (.init(name: name, owner: owner, sha: sha, state: .notrun, detail: detail, lines: []), check, .init(check: check))
        }

        static func objects(_ output: Swift.String) -> [JSON] {
            output.split(separator: "\n").filter { $0.hasPrefix("{") }.compactMap { text in
                do { return try JSON.parse(Swift.String(text)) } catch { return nil }
            }
        }

        static func counts<Counts: JSON.Coded>(_: Counts.Type, in objects: [JSON], of name: Swift.String, status: Swift.Int) -> Counts? {
            guard status == 0, let said = objects.first(where: { Swift.String($0["package"]) == name }) else { return nil }
            do { return try Counts(json: said) } catch { return nil }
        }

        static func first(_ text: Swift.String) -> Swift.String {
            let line = text.split(separator: "\n").first { !$0.allSatisfy(\.isWhitespace) }.map(Swift.String.init) ?? ""
            return Swift.String(line.prefix(300))
        }
    }
#endif
