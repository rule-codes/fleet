#if Command
    import Product_Macro
    package import Fleet

    import struct Swift.String

    extension Fleet.CI.Validation {
        @Memberwise
        package struct Finding: Sendable, Equatable {
            package let repository: Fleet::Fleet.Repository.Slug
            package let rule: Code
            package let message: String
        }
    }

    extension Fleet.CI.Validation.Finding {

        package var tsv: String {
            "\(repository)\t\(rule)\t\(String(message.map { $0 == "\t" || $0 == "\n" ? " " : $0 }))"
        }
    }
#endif
