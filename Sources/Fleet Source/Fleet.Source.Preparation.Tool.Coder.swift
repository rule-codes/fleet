#if Command
    internal import File_System
    package import JSON
    package import Fleet
    package import Lint_Check

    extension Fleet.Source.Preparation.Tool {
        package struct Coder: JSON.Coding {
            package let object = JSON.Object(
                JSON.Member("origin", Fleet.Source.Preparation.Tool.Origin.coder),
                JSON.Member("digest", Lint.Check.Profile.Digest.coder)
            )

            package init() {}
        }
    }
#endif
