#if Command
    package import Git
    package import JSON
    package import Fleet
    package import Sweep

    extension Fleet.Sweep {
        package struct Broken: Swift.Sendable {
            package let code: Swift.String
            package let judge: Swift.String
            package let at: Swift.Int
            package private(set) var check: Sweep::Sweep.Check?
            package let lines: [JSON]
            package let verdicts: [JSON]

            package init(code: Swift.String, judge: Swift.String, at: Swift.Int, check: Sweep::Sweep.Check? = nil, lines: [JSON] = [], verdicts: [JSON] = []) {
                self.code = code
                self.judge = judge
                self.at = at
                self.check = check
                self.lines = lines
                self.verdicts = verdicts
            }
        }
    }

    extension Fleet.Sweep.Broken {
        package static let again = 7 * 86_400

        package func standing(code: Swift.String, judge: Swift.String, sha: Git.Object.ID, measurement: Sweep::Sweep.Measurement?, now: Swift.Int) -> Fleet.Sweep.Broken.Standing {
            guard self.code == code, self.judge == judge, let check else { return .owed }
            if check.state == .notrun { return now - at >= Self.again ? .retried : .held }
            return check.sha == sha && check.measurement?.key == measurement?.key ? .held : .moved
        }

        package func moved(to sha: Git.Object.ID, measurement: Sweep::Sweep.Measurement?) -> Self {
            var moved = self
            moved.check?.sha = sha
            moved.check?.measurement = measurement
            return moved
        }
    }

    extension Fleet.Sweep.Broken {
        package init(json: JSON) throws(JSON.Error) {
            self.init(
                code: Swift.String(json["code"]),
                judge: Swift.String(json["judge"]),
                at: Swift.Int(json["at"]) ?? 0,
                check: json["check"].isNull ? nil : try .init(json: json["check"]),
                lines: json["lines"].array.map { Swift.Array($0) } ?? [],
                verdicts: json["verdicts"].array.map { Swift.Array($0) } ?? []
            )
        }

        package var json: JSON {
            get throws(JSON.Error) {
                .object([
                    ("code", .string(code)), ("judge", .string(judge)), ("at", .number(at)), ("check", try check?.json ?? .null),
                    ("lines", .array(lines)), ("verdicts", .array(verdicts)),
                ])
            }
        }
    }
#endif
