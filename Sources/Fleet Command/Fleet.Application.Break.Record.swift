#if Command
    import Test
    import Test_Mutation
    internal import Source_Identity
    import File_System
    import JSON
    import Fleet
    import Fleet_Reason

    extension Fleet.Application.Break {
        struct Record {
            let file: Swift.String
            private(set) var verdicts: [Swift.String: Verdict]
        }
    }

    extension Fleet.Application.Break.Record {
        typealias Verdict = Fleet.Application.Break.Verdict

        init(at file: Swift.String) throws(Fleet::Fleet.Error) {
            var verdicts: [Swift.String: Verdict] = [:]
            if File.System.Stat.exists(at: try Fleet.Application.Compose.path(file)) {
                for line in try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file)).split(separator: "\n") {
                    let entry: JSON
                    do throws(JSON.Error) { entry = try JSON.parse(Swift.String(line)) } catch { continue }
                    guard let key = Swift.String(Optional(entry["break"])), let spelled = Swift.String(Optional(entry["verdict"])),
                        let verdict = Verdict(spelled: spelled)
                    else { continue }
                    verdicts[key] = verdict
                }
            }
            self.init(file: file, verdicts: verdicts)
        }

        static func keys(_ breaks: [Test::Test.Mutation]) -> [Test::Test.Mutation: Swift.String] {
            var seen: [Swift.String: Swift.Int] = [:]
            var keys: [Test::Test.Mutation: Swift.String] = [:]
            for found in breaks.sorted(by: { ($0.file.string, $0.position) < ($1.file.string, $1.position) }) {
                let code = "\(found.identity.name) \(found.identity.digest) \(found.change)"
                let count = seen[code, default: 0] + 1
                seen[code] = count
                keys[found] = "\(code) #\(count)"
            }
            return keys
        }

        mutating func add(_ judged: [(key: Swift.String, verdict: Verdict)]) throws(Fleet::Fleet.Error) {
            for (key, verdict) in judged { verdicts[key] = verdict }
            var text = ""
            for (key, verdict) in verdicts.sorted(by: { $0.key < $1.key }) {
                let entry: JSON = .object([("break", .string(key)), ("verdict", .string(verdict.spelled))])
                text += entry.serialize() + "\n"
            }
            try Fleet.Application.Compose.write(text, at: file)
        }
    }

    extension Fleet.Application.Break.Verdict {
        var spelled: Swift.String {
            switch self {
            case .unnoticed: "unnoticed"
            case .noticed: "noticed"
            case .stopped: "stopped"
            }
        }

        init?(spelled: Swift.String) {
            switch spelled {
            case "unnoticed": self = .unnoticed
            case "noticed": self = .noticed
            case "stopped": self = .stopped
            default: return nil
            }
        }
    }
#endif
