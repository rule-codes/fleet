#if Command
    internal import Source_Identity
    import File_System
    import JSON
    import Fleet
    import Fleet_Reason

    extension Fleet.Application {
        enum Reasons {}
    }

    extension Fleet.Application.Reasons {
        static let help = """
            A recorded reason is a last resort. It is an entry of the JSON array in \(Fleet::Fleet.Reason.file), one file for \
            traps, waivers, break, conformances and allocations: {"place": …, "digest": …, "claim": …, "reason": …, "writer": 7835}. \
            Place and digest are copied from this command's output; the digest is made of the code the reason speaks \
            about, so a change of that code ends the reason. Writer is the number of the coordination job that wrote the \
            reason; the command does not check that the job exists. A reason counts at once, and no longer when its code \
            changed or is gone; its place is then a finding again, and the output says so.
            """

        static func read(
            _ file: Swift.String,
            in root: Swift.String,
            claims: Swift.Set<Fleet::Fleet.Reason.Claim>
        ) throws(Fleet::Fleet.Error) -> [Fleet::Fleet.Reason] {
            let path = try Fleet.Application.Compose.path(file.hasPrefix("/") ? file : "\(root)/\(file)")
            if file == Fleet::Fleet.Reason.file, !File.System.Stat.exists(at: path) { return [] }
            return try Fleet::Fleet.Reason.list(parsing: try Fleet.Application.Rename.text(at: path)).filter { claims.contains($0.claim) }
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

        static func lines(_ judged: Fleet::Fleet.Reason.Judged, json: Swift.Bool) -> [Swift.String] {
            let refused = judged.refused.map { reason, fault in
                json
                    ? JSON.object([
                        ("state", .string("reason that does not count")), ("place", .string(reason.place.name)), ("digest", .string(reason.place.digest.description)),
                        ("cause", .string(fault.spelled)), ("reason", .string(reason.text)),
                    ]).serialize()
                    : "reason that does not count\t\(reason.place.name)\t\(reason.place.digest)\t\(fault.spelled)\t\(reason.text)"
            }
            let total =
                json
                ? JSON.object([("reasons that count", .number(judged.counted.count)), ("reasons that do not count", .number(judged.refused.count))]).serialize()
                : judged.summary
            return refused + [total]
        }
    }
#endif
