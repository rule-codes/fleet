#if Command
    internal import Fleet

    extension Fleet.CI.Canon.Gitignore {
        package enum Capability: String, CaseIterable, Sendable, Equatable {
            case benchmark = "benchmark baseline"
            case snapshot = "snapshot baseline"
            case provenance = "fixture provenance manifest"
        }
    }

    extension Fleet.CI.Canon.Gitignore.Capability {

        package var admission: String {
            switch self {
            case .benchmark: "!**/.benchmarks/"
            case .snapshot: "!**/.snapshots/"
            case .provenance: "!**/Fixtures/MANIFEST.md"
            }
        }

        package static var block: String {
            "# Closed semantic capability admissions\n"
                + allCases.map(\.admission).joined(separator: "\n") + "\n"
        }
    }
#endif
