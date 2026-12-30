#if Command
    import Fleet
    import JSON
    import Path
    import Source_Measurement

    enum Fixture {
        static let engine = Fleet.Source.Engine.ID("swiftlint")
        static let rule = Fleet.Source.Check.ID(engine: engine, token: "line_length")
        static let reason = Fleet.Source.Reason(code: "stopped", detail: "no output")

        static let ruleForm = #"{"engine":"swiftlint","token":"line_length"}"#
        static let reasonForm = #"{"code":"stopped","detail":"no output"}"#

        static func form<Value: JSON.Coded>(_ value: Value) throws(JSON.Error) -> Swift.String { try Value.serialize(value).serialize() }

        static func rule(_ token: Swift.String, of engine: Swift.String = "swiftlint") -> Fleet.Source.Check.ID {
            .init(engine: .init(engine), token: token)
        }

        static func finding(
            _ file: Swift.String = "A.swift",
            line: Swift.UInt = 3,
            rule: Fleet.Source.Check.ID = Self.rule,
            severity: Diagnostic.Severity = .error,
            path: Path? = "/repo/A.swift",
            repair: Fleet.Source.Repair.Capability = .automatic
        ) -> Fleet.Source.Finding {
            .init(
                rule: rule,
                diagnostic: .init(
                    location: .init(fileID: file, filePath: path, line: .init(line), column: 7),
                    severity: severity,
                    identifier: rule.token,
                    message: "too long"
                ),
                repair: repair
            )
        }
    }
#endif
