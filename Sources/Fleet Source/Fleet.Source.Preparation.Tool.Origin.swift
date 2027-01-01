#if Command
    internal import File_System
    internal import JSON
    internal import Fleet
    internal import Lint_Check

    extension Fleet.Source.Preparation.Tool {
        package enum Origin: Sendable, Equatable {
            case published(asset: Swift.String)
            case local
        }
    }
#endif
