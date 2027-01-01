#if Command
    internal import File_System
    package import JSON
    internal import Product_Macro
    package import Fleet
    package import Lint_Check

    extension Fleet.Source.Preparation {
        @Memberwise
        package struct Tool: Sendable {
            package let origin: Origin
            package let digest: Lint.Check.Profile.Digest
        }
    }

    extension Fleet.Source.Preparation.Tool {
    }

    extension Fleet.Source.Preparation.Tool: JSON.Coded {
        package static var coder: Coder { Coder() }
    }
#endif
