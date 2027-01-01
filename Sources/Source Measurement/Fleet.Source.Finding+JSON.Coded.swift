#if Command
    internal import Path

    extension Fleet.Source.Finding: JSON.Coded {
        package struct Coder: JSON.Coding {
            package let object = JSON.Object(
                JSON.Member("rule", Fleet::Fleet.Source.Check.ID.coder),
                JSON.Member("fileID", JSON.String()),
                JSON.Member("filePath", JSON.Optional(JSON.String())),
                JSON.Member("line", JSON.String()),
                JSON.Member("column", JSON.String()),
                JSON.Member("severity", JSON.String()),
                JSON.Member("identifier", JSON.String()),
                JSON.Member("message", JSON.String()),
                JSON.Member("repair", Fleet::Fleet.Source.Repair.Capability.coder)
            )

            package init() {}
        }

        package static var coder: Coder { Coder() }
    }

    extension Fleet.Source.Finding.Coder {
        package typealias Input = JSON.Span.Stream
        package typealias Output = Fleet::Fleet.Source.Finding
        package typealias Failure = JSON.Error

        package var shape: JSON.Shape { object.shape }

        package func parse(_ input: inout JSON.Span.Stream) throws(JSON.Error) -> Fleet::Fleet.Source.Finding {
            let (rule, fileID, file, line, column, severity, identifier, message, repair) =
                try object.parse(&input)
            let level: Diagnostic.Severity
            switch severity {
            case "error": level = .error
            case "warning": level = .warning
            case "note": level = .note
            case "remark": level = .remark
            default: throw .typeMismatch(expected: "diagnostic severity", got: severity)
            }
            guard let line = Swift.UInt(line), let column = Swift.UInt(column) else {
                throw .typeMismatch(expected: "source location", got: "invalid")
            }
            let filePath: Path?
            do throws(Path.Error) {
                filePath = try file.map { text throws(Path.Error) in try Path(validating: text) }
            } catch {
                throw .typeMismatch(expected: "file path", got: error.description)
            }
            return Fleet::Fleet.Source.Finding(
                rule: rule,
                diagnostic: .init(
                    location: .init(
                        fileID: fileID,
                        filePath: filePath,
                        line: Text.Line.Number(line),
                        column: Text.Line.Column(_unchecked: Cardinal(column))
                    ),
                    severity: level,
                    identifier: identifier,
                    message: message
                ),
                repair: repair
            )
        }

        package func serialize(
            _ output: borrowing Fleet::Fleet.Source.Finding,
            into buffer: inout Buffer
        ) throws(JSON.Error) {
            let finding = copy output
            let severity: Swift.String
            switch finding.diagnostic.severity {
            case .error: severity = "error"
            case .warning: severity = "warning"
            case .note: severity = "note"
            case .remark: severity = "remark"
            }
            let location = finding.diagnostic.location
            try object.serialize(
                (
                    finding.rule,
                    location.file.id,
                    location.file.path?.string,
                    location.line.description,
                    location.column.description,
                    severity,
                    finding.diagnostic.identifier,
                    finding.diagnostic.message,
                    finding.repair
                ),
                into: &buffer
            )
        }
    }
#endif
