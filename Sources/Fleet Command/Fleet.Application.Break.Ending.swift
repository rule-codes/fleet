#if Command
    import Fleet

    extension Fleet.Application.Break {
        enum Ending: Hashable {
            case killed(signal: Swift.Int, building: Swift.Bool)
            case unbuilt
            case failed
        }
    }

    extension Fleet.Application.Break.Ending {
        init(code: Swift.Int, output: Swift.String) {
            if (129...192).contains(code) {
                self = .killed(signal: code - 128, building: !output.contains("Test run started") && !output.contains("Test Suite '"))
            } else {
                self = output.contains("error: Build failed") ? .unbuilt : .failed
            }
        }

        var isKilled: Swift.Bool {
            if case .killed = self { true } else { false }
        }

        var said: Swift.String {
            switch self {
            case .killed(let signal, building: true): "the build was killed by \(Self.spelled(signal))"
            case .killed(let signal, building: false): "swift test was killed by \(Self.spelled(signal)) while the tests ran"
            case .unbuilt: "the package does not build"
            case .failed: "the tests fail"
            }
        }

        private static func spelled(_ signal: Swift.Int) -> Swift.String {
            switch signal {
            case 9: "signal 9 (SIGKILL), which Linux sends when no memory is left"
            case 15: "signal 15 (SIGTERM)"
            default: "signal \(signal)"
            }
        }
    }
#endif
