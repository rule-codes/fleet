#if Command
    import Git
    import JSON
    import Fleet
    import Fleet_Counted

    extension Fleet::Fleet.Counted.Baseline {
        var kept: Swift.String {
            let order = { (lhs: Call, rhs: Call) in (lhs.target, lhs.call) < (rhs.target, rhs.call) }
            func named(_ call: Call) -> [(Swift.String, JSON)] {
                [("target", .string(call.target)), ("call", .string(call.call)), ("labels", .string(call.labels))]
            }
            let counted: [JSON] = counts.sorted { order($0.key, $1.key) }.map { call, found in
                let apart: [(Swift.String, JSON)] = found.apart.map { [("apart", .number($0))] } ?? []
                return .object(named(call) + [("count", .number(found.count)), ("values", .string(found.values))] + apart)
            }
            let uncounted: [JSON] = reasons.sorted { order($0.key, $1.key) }.map { call, reason in
                .object(named(call) + [("reason", .string(reason))])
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
            func call(_ row: JSON) -> Call? {
                guard let target = Swift.String(row["target"] as JSON?), let call = Swift.String(row["call"] as JSON?),
                    let labels = Swift.String(row["labels"] as JSON?)
                else { return nil }
                return .init(target: target, call: call, labels: labels)
            }
            guard let counted = document["counted"].array, let uncounted = document["uncounted"].array else { return nil }
            self.init(commit: commit)
            for row in counted {
                guard let call = call(row), let count = Swift.Int(row["count"]), let values = Swift.String(row["values"] as JSON?) else { return nil }
                counts[call] = .init(count: count, values: values, apart: Swift.Int(row["apart"]))
            }
            for row in uncounted {
                guard let call = call(row), let reason = Swift.String(row["reason"] as JSON?) else { return nil }
                reasons[call] = reason
            }
        }
    }
#endif
