#if Command
    internal import Source
    internal import Source_Identity
    import Console
    import File_System
    import JSON
    import Fleet
    import Fleet_Reason

    extension Fleet.Application {
        enum Reasons {}
    }

    extension Fleet.Application.Reasons {
        static let help = """
            A recorded reason is a last resort. It is stated on rule.codes with the signed-in tool census_verdict, for \
            traps, waivers, break, conformances and allocations alike: --state prints each place without a reason as a \
            row for it, one JSON object a line, complete but for claim, reason, job (the number of the coordination job \
            that states it) and session. The digest is made of the code the reason speaks \
            about, so a change of that code ends the reason, and a reason for the new code can be stated before the \
            push. A reason counts at once, and no longer when its code \
            changed or is gone; its place is then a finding again, and the output says so. A wrong reason is stated \
            again with the verdict withdrawn. The command asks rule.codes once for the reasons of the repository that \
            the checkout's origin names, or --repository, and keeps the answer as reasons.json under the build directory. Without a \
            connection it takes the kept answer and says from when it is; with neither, or for a repository that \
            rule.codes does not know or shows only after a sign-in, it says that the reasons were not read and its exit status \
            is 2. --reasons reads a file in place of asking: a saved answer, of which a repository it lacks is still asked for, \
            or a JSON array of reasons being tried for this package, each with place, digest, claim, reason and job.

            With --json, traps, waivers and break print one line for each place that can have a reason, whatever its \
            list, with state place, check, place, digest, list, file, line and the code the reason speaks of, and shared \
            where another place has the same digest; then each reason that does not count; and last the number of places, \
            in all and per list, and of the reasons that count and that do not. allocations --count gives these on the \
            line of each declaration not counted that a reason can speak of, with state, check, place, digest, list and \
            code, without file and line, and the numbers on the package's line. census report makes of these lines the \
            record that census joins the stated reasons with.
            """

        static let options = (
            reasons: "A saved answer of rule.codes, or a list of reasons being tried, read in place of asking (default: ask).",
            repository: "The repository whose reasons count here, as owner/name (default: the one the origin names).",
            state: "Print only each place without a reason, as a row for census_verdict."
        )

        static func read(in root: Swift.String) throws(Fleet::Fleet.Error) -> [Fleet::Fleet.Reason] {
            let path = try Fleet.Application.Compose.path("\(root)/\(Fleet::Fleet.Reason.file)")
            guard File.System.Stat.exists(at: path) else { return [] }
            return try Fleet::Fleet.Reason.list(parsing: try Fleet.Application.Rename.text(at: path))
        }

        static func say(_ line: Swift.String) { Console.Output.error(line + "\n") }

        static func rows(
            _ places: [Source::Source.Identity],
            report: Swift.String,
            of repository: Fleet::Fleet.Repository.Slug
        ) -> [Swift.String] {
            var seen: Swift.Set<Source::Source.Identity> = []
            return places.filter { seen.insert($0).inserted }.map { place in
                JSON.object([
                    ("report", .string(report)), ("repository", .string(repository.description)), ("path", .string(place.name)),
                    ("digest", .string(place.digest.description)), ("verdict", .string("stands")),
                ]).serialize()
            }
        }

        static func fault(
            in reason: Fleet::Fleet.Reason,
            state: @Sendable (Fleet.Application.Issue) async -> Fleet.Application.Issue.State = { await Fleet.Application.Issue.state(of: $0) }
        ) async -> Swift.String? {
            let issues = Fleet.Application.Issue.named(in: reason.text) + Fleet.Application.Issue.linked(in: reason.text)
            guard !issues.isEmpty else { return "its reason names no issue as owner/name#number or its URL" }
            for issue in issues where await state(issue) != .closed { return nil }
            return "its reason names \(issues.map { "\($0.repository)#\($0.number)" }.joined(separator: ", ")), which is no open issue"
        }

        static func shared(_ places: [Source::Source.Identity]) -> Swift.Set<Source::Source.Identity> {
            var seen: Swift.Set<Source::Source.Identity> = []
            return Swift.Set(places.filter { !seen.insert($0).inserted })
        }

        static func place(
            _ check: Swift.String,
            list: Swift.String,
            at place: Source::Source.Identity,
            file: Swift.String? = nil,
            line: Swift.Int? = nil,
            code: Swift.String,
            shared: Swift.Set<Source::Source.Identity>
        ) -> [(Swift.String, JSON)] {
            var fields: [(Swift.String, JSON)] = [
                ("state", .string("place")), ("check", .string(check)), ("place", .string(place.name)), ("digest", .string(place.digest.description)),
                ("list", .string(list)),
            ]
            if let file { fields.append(("file", .string(file))) }
            if let line { fields.append(("line", .number(line))) }
            fields.append(("code", .string(code)))
            return fields + (shared.contains(place) ? [("shared", JSON.bool(true))] : [])
        }

        static func closing(_ lists: [Swift.String], _ judged: Fleet::Fleet.Reason.Judged) -> [(Swift.String, JSON)] {
            var names: [Swift.String] = []
            var counts: [Swift.String: Swift.Int] = [:]
            for list in lists {
                if counts[list] == nil { names.append(list) }
                counts[list, default: 0] += 1
            }
            return [("places", .number(lists.count)), ("places per list", JSON.object(names.map { ($0, .number(counts[$0, default: 0])) }))] + totals(judged)
        }

        static func totals(_ judged: Fleet::Fleet.Reason.Judged) -> [(Swift.String, JSON)] {
            [("reasons that count", .number(judged.counted.count)), ("reasons that do not count", .number(judged.refused.count))]
        }

        static func refused(_ judged: Fleet::Fleet.Reason.Judged, json: Swift.Bool) -> [Swift.String] {
            judged.refused.map { reason, fault in
                json
                    ? JSON.object([
                        ("state", .string("reason that does not count")), ("place", .string(reason.place.name)), ("digest", .string(reason.place.digest.description)),
                        ("cause", .string(fault.spelled)), ("reason", .string(reason.text)),
                    ]).serialize()
                    : "reason that does not count\t\(reason.place.name)\t\(reason.place.digest)\t\(fault.spelled)\t\(reason.text)"
            }
        }

        static func lines(_ judged: Fleet::Fleet.Reason.Judged, json: Swift.Bool) -> [Swift.String] {
            refused(judged, json: json) + [json ? JSON.object(totals(judged)).serialize() : judged.summary]
        }
    }
#endif
