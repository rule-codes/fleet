#if Command
    internal import Fleet

    extension Fleet.Sweep {
        package enum Method: Swift.String, Swift.CaseIterable, Swift.Sendable {
            case tests
            case package
            case allocations
            case validate
            case hops
            case hidden
            case secrets
            case traps
            case waivers
            case `break`
            case interface
            case readme
            case coverage
            case conformances
            case laws
            case standard
        }
    }

    extension Fleet.Sweep.Method {
        package var prefixes: [Swift.String] {
            let command = "Sources/Fleet Command/Fleet.Application."
            let keying = [
                "Fleet Sweep/Fleet.Sweep.Method", "Fleet Sweep/Fleet.Sweep.Subject", "Fleet Sweep/Fleet.Sweep.Lint.Identity", "Fleet Command/Fleet.Application.Sweep.Measuring",
                "Fleet Command/Fleet.Application.Sweep.Form", "Fleet Command/Fleet.Application.Sweep.Pinned",
            ].map {
                "Sources/\($0).swift"
            }
            let counting = ["Sources/Fleet Sweep/Fleet.Sweep.Checks", command + "Sweep.Checks", command + "Sweep.step", command + "Sweep.swift"]
            let reporting = ["Sources/Fleet Sweep/Fleet.Sweep.Reports", command + "Sweep.Reports", command + "Sweep.swift"]
            let deciding: [Swift.String]? =
                switch self {
                case .tests, .package, .standard:
                    nil

                case .allocations:
                    counting + [
                        command + "Allocations", command + "Rename", command + "Sweep.Lint.swift", command + "Reasons", command + "Sweep.Reasons", "Sources/Fleet Counted/", "Sources/Fleet Reason/",
                    ]

                case .validate:
                    counting + ["Sources/Fleet Command/Fleet.CI.Command", "Sources/Fleet CI Validation/", "Sources/Fleet Repository Policy/"]

                case .hops:
                    counting + [command + "Hops", command + "Allocations"]

                case .hidden:
                    counting + [command + "Hidden", command + "Allocations", command + "Coverage"]

                case .secrets:
                    counting + [command + "Secrets", command + "Allocations", command + "Coverage"]

                case .traps:
                    counting + [command + "Traps", command + "Reasons", command + "Sweep.Reasons", command + "origin.swift", "Sources/Fleet Reason/"]

                case .waivers:
                    counting + [command + "Waivers", command + "Reasons", command + "Sweep.Reasons", "Sources/Fleet Reason/"]

                case .break:
                    []

                case .interface:
                    reporting

                case .readme:
                    reporting + [
                        command + "Readme", command + "Laws", "Sources/Fleet Readme/", "Sources/Fleet Standard/", "Sources/Fleet Laws/", "Sources/Fleet/Fleet.Inventory",
                        "Sources/Fleet Sweep/Fleet.Sweep.Checks",
                    ]

                case .coverage:
                    reporting + [
                        command + "Coverage", command + "Allocations", command + "Break.Timed", command + "Sweep.Lint.swift",
                        "Sources/Fleet Coverage/", "Sources/Fleet Counted/", "Sources/Fleet Sweep/Fleet.Sweep.Reason",
                    ]

                case .conformances:
                    reporting + [
                        command + "Conformances", command + "Allocations", command + "Sweep.Lint.swift", command + "Reasons", command + "Sweep.Reasons", "Sources/Fleet Counted/",
                        "Sources/Fleet Reason/",
                    ]

                case .laws:
                    reporting + [
                        command + "Laws", command + "Coverage", command + "Allocations", command + "Break.Timed", command + "Sweep.Lint.swift",
                        "Sources/Fleet Laws/", "Sources/Fleet Readme/Fleet.Readme.Manifest", "Sources/Fleet Coverage/", "Sources/Fleet Counted/",
                    ]
                }
            guard let deciding else { return [] }
            return keying + deciding
        }

        package var packages: [Swift.String] {
            let counting = ["benchmark", "dwarf", "ecma-48", "kernel", "object-code", "package", "package-manager", "source", "swift-syntax"]
            let testing = counting + ["llvm-bitcode-file-format", "test"]
            let reading = ["compiler", "compiler-symbol", "package-manager"]
            return switch self {
            case .tests, .package, .standard, .break: []
            case .allocations, .hops: counting
            case .validate: ["lint", "package", "package-manager"]
            case .hidden, .secrets, .coverage: testing
            case .traps: ["compiler", "compiler-syntax", "package-manager", "source", "source-trap", "swift-syntax"]
            case .waivers: ["package-manager", "source", "swift-syntax"]
            case .interface: reading
            case .readme: testing + reading + ["markdown"]
            case .conformances: counting
            case .laws: testing + reading + ["markdown"]
            }
        }

        package var isSlow: Swift.Bool { self == .break }

        package func version(listing: Swift.String, revisions: [Swift.String: Swift.String]) -> Swift.String {
            guard !isSlow else { return "\(rawValue):\(revision)" }
            let prefixes = prefixes
            let title = Fleet.Sweep.Lint.Identity.title("rule \(rawValue) \(revision)", of: packages, at: revisions)
            let digest = Fleet.Sweep.Lint.Identity.digest(listing: listing, title: title) { path in
                prefixes.contains { path.hasPrefix($0) }
            }
            return "\(rawValue):\(digest)"
        }
    }
#endif
