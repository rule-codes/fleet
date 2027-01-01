#if Command
    import Fleet
    package import Lint_Check

    extension Fleet.Source.Policy.Asset {
        package enum Origin: Sendable, Equatable {
            case release(base: Swift.String)
            case releaseArchive(
                base: Swift.String,
                archive: Swift.String,
                digest: Lint_Place::Lint.Check.Profile.Digest,
                member: Swift.String
            )
            case xcode(
                application: Swift.String,
                version: Swift.String,
                relativePath: Swift.String
            )
            case toolchain(
                release: Swift.String,
                distribution: Swift.String,
                executable: Swift.String
            )
        }
    }
#endif
