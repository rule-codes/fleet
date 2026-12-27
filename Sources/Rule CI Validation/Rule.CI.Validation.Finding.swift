#if Command
    import Product_Macro
    package import Rule

    import struct Swift.String

    extension Rule.CI.Validation {
        @Memberwise
        package struct Finding: Sendable, Equatable {
            package let repository: Rule::Rule.Repository.Slug
            package let rule: Code
            package let message: String
        }
    }

    extension Rule.CI.Validation.Finding {

        package var tsv: String {
            "\(repository)\t\(rule)\t\(String(message.map { $0 == "\t" || $0 == "\n" ? " " : $0 }))"
        }
    }
#endif
