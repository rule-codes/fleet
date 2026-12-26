#if Command
    import File_System
    import JSON
    import Rule
    import Rule_Reason

    extension Rule.Application {
        enum Reasons {}
    }

    extension Rule.Application.Reasons {
        static let help = """
            A recorded reason is a last resort. It is an entry of the JSON array in \(Rule::Rule.Reason.file), one file for \
            traps, waivers, break, conformances and allocations: {"place": …, "digest": …, "claim": …, "reason": …, "writer": 7835, "reader": 7840}. \
            Place and digest are copied from this command's output; the digest is made of the code the reason speaks \
            about, so a change of that code ends the reason. Writer is the number of the coordination job that wrote the \
            reason, reader that of the job that read it and agreed. A reason does not count while no other job read it, \
            when one job is both writer and reader, or when its code changed or is gone; its place then stays a finding, \
            and the output says which it is. The command compares the two numbers and nothing more: it does not check that \
            the jobs exist, that the reader truly read the reason, or whether one session did both jobs.
            """

        static func read(
            _ file: Swift.String,
            in root: Swift.String,
            claims: Swift.Set<Rule::Rule.Reason.Claim>
        ) throws(Rule::Rule.Error) -> [Rule::Rule.Reason] {
            let path = try Rule.Application.Compose.path(file.hasPrefix("/") ? file : "\(root)/\(file)")
            if file == Rule::Rule.Reason.file, !File.System.Stat.exists(at: path) { return [] }
            return try Rule::Rule.Reason.list(parsing: try Rule.Application.Rename.text(at: path)).filter { claims.contains($0.claim) }
        }

        static func fault(
            in reason: Rule::Rule.Reason,
            state: @Sendable (Rule.Application.Lint.Growth.Issue) async -> Rule.Application.Lint.Growth.Issue.State = { await Rule.Application.Fork.state(of: $0) }
        ) async -> Swift.String? {
            let issues = Rule.Application.Lint.Growth.Issue.named(in: reason.text) + Rule.Application.Lint.Growth.Issue.linked(in: reason.text)
            guard !issues.isEmpty else { return "its reason names no issue as owner/name#number or its URL" }
            for issue in issues where await state(issue) != .closed { return nil }
            return "its reason names \(issues.map { "\($0.repository)#\($0.number)" }.joined(separator: ", ")), which is no open issue"
        }

        static func lines(_ judged: Rule::Rule.Reason.Judged, json: Swift.Bool) -> [Swift.String] {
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
