#if Command
    import Git
    import JSON
    import Fleet
    import Fleet_Counted

    extension Fleet::Fleet.Counted.Baseline {
        var kept: Swift.String {
            let order = { (lhs: Call, rhs: Call) in (lhs.target, lhs.call) < (rhs.target, rhs.call) }
            let counted: [JSON] = counts.sorted { order($0.key, $1.key) }.map { call, count in
                .object([("target", .string(call.target)), ("call", .string(call.call)), ("count", .number(count))])
            }
            let uncounted: [JSON] = reasons.sorted { order($0.key, $1.key) }.map { call, reason in
                .object([("target", .string(call.target)), ("call", .string(call.call)), ("reason", .string(reason))])
            }
            return JSON.object([("counted", .array(counted)), ("uncounted", .array(uncounted))]).serialize()
        }

        init?(kept text: Swift.String, commit: Git::Git.Object.ID?) {
            let document: JSON
            do throws(JSON.Error) {
                document = try JSON.parse(text)
            } catch {
                return nil
            }
            guard let counted = document["counted"].array, let uncounted = document["uncounted"].array else { return nil }
            self.init(commit: commit)
            for row in counted {
                guard let target = Swift.String(row["target"] as JSON?), let call = Swift.String(row["call"] as JSON?),
                    let count = Swift.Int(row["count"])
                else { return nil }
                counts[.init(target: target, call: call)] = count
            }
            for row in uncounted {
                guard let target = Swift.String(row["target"] as JSON?), let call = Swift.String(row["call"] as JSON?),
                    let reason = Swift.String(row["reason"] as JSON?)
                else { return nil }
                reasons[.init(target: target, call: call)] = reason
            }
        }
    }
#endif
