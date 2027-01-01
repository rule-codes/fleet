#if Command
    import Fleet
    import JSON

    extension Fleet.Application.Lint.Conformed {
        struct Finding: Sendable, Hashable {
            let target: Swift.String
            let type: Swift.String
            let conformance: Swift.String
            let finding: Swift.String
        }
    }

    extension Fleet.Application.Lint.Conformed.Finding {
        static func all(in answer: Swift.String) throws(Fleet::Fleet.Error) -> [Self] {
            var findings: [Self] = []
            for line in answer.split(separator: "\n") {
                let row: JSON
                do throws(JSON.Error) {
                    row = try JSON.parse(Swift.String(line))
                } catch {
                    throw .configuration("rule codes conformances gave a line that is no JSON: \(error)")
                }
                guard let finding = Swift.String(row["finding"] as JSON?) else { continue }
                findings.append(
                    Self(target: Swift.String(row["target"]), type: Swift.String(row["type"]), conformance: Swift.String(row["conformance"]), finding: finding)
                )
            }
            return findings
        }

        static var excusable: Swift.String { "declared and inferred" }

        private var said: Swift.String { "\(type) of \(target): \(conformance) is \(finding)" }

        var note: Swift.String { "note: [conformances] \(said), at origin/main too" }

        var failure: Swift.String {
            "error: [conformances] \(said), by this change; `rule codes conformances --write` writes it"
        }
    }
#endif
