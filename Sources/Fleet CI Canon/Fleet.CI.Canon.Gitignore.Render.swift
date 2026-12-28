#if Command
    import ASCII
    package import Fleet

    extension Fleet.CI.Canon.Gitignore {
        package struct Render: Sendable, Equatable {
            package let canon: String

            package init(canon: Fleet.CI.Canon.Gitignore) throws(Error) {
                guard canon.isGenerated else { throw .terminatorAbsent }
                let normalized = canon.text.normalized(to: .lf)
                guard
                    normalized.contains(
                        Fleet.CI.Canon.Gitignore.Capability.block
                    )
                else { throw .capabilityBlockAbsent }
                self.canon = canon.text
            }
        }
    }

    extension Fleet.CI.Canon.Gitignore.Render {
        package func callAsFunction(
            over existing: Fleet.CI.Canon.Gitignore?
        ) -> String {
            _ = existing
            return canon
        }
    }

    extension Fleet.CI.Canon.Gitignore.Render.Error {
        package var message: String {
            switch self {
            case .terminatorAbsent:
                "canon has no \(Fleet.CI.Canon.Gitignore.terminator) marker"

            case .capabilityBlockAbsent:
                "canon has no closed capability admission block"
            }
        }
    }
#endif
