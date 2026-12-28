#if Command
    internal import Fleet

    import struct Swift.String

    extension Fleet.CI.Validation {
        package enum Defect: Swift.Error, Sendable, Equatable {
            case unreadableSubject(root: String, reason: String)

            case unreadableFile(path: String)
        }
    }

    extension Fleet.CI.Validation.Defect {

        package var message: String {
            switch self {
            case .unreadableSubject(let root, let reason):
                "subject root is not a readable directory: \(root) (\(reason))"

            case .unreadableFile(let path):
                "file could not be read: \(path)"
            }
        }
    }
#endif
