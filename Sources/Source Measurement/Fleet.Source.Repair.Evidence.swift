#if Command
    internal import JSON_Macros
    package import Lint_Place
    internal import Product_Macro

    extension Fleet.Source.Repair {
        @Coded
        @Memberwise
        package struct Evidence: Hashable, Sendable {
            package let file: Swift.String
            package let rule: Fleet::Fleet.Source.Check.ID
            package let disposition: Disposition
        }
    }

    extension Fleet.Source.Repair.Evidence {
        package static func refusals(for findings: [Fleet::Fleet.Source.Finding]) -> [Self] {
            var keys: Swift::Set<Swift::String> = []
            var evidence: [Self] = []
            for finding in findings {
                guard case .unavailable(let reason) = finding.repair,
                    let file = finding.diagnostic.location.file.path?.string,
                    keys.insert(file + "\u{0}" + finding.rule.engine.token + "\u{0}" + finding.rule.token)
                        .inserted
                else { continue }
                evidence.append(.init(file: file, rule: finding.rule, disposition: .refused(reason)))
            }
            return evidence
        }
    }

    extension Fleet.Source.Repair.Evidence {
        package typealias Edit = Lint.Rule.Repair.Edit<Swift.String, Swift.String>
    }
#endif
