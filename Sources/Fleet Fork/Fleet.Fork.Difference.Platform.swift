#if Command
    package import Fleet

    extension Fleet.Fork.Difference {
        package enum Platform: Swift.String, Swift.CaseIterable {
            case linux = "Linux"
            case macOS
            case windows = "Windows"
        }
    }

    extension Fleet.Fork.Difference.Platform {
        package init?(_ name: Swift.String) {
            guard let platform = Self.allCases.first(where: { $0.isNamed(name) }) else { return nil }
            self = platform
        }

        package init?(sweep platform: Swift.String) {
            if platform.hasPrefix("linux") {
                self = .linux
            } else {
                self.init(platform)
            }
        }

        private func isNamed(_ name: Swift.String) -> Swift.Bool {
            rawValue.lowercased() == name.lowercased()
        }

        package static var current: Fleet.Fork.Difference.Platform {
            #if os(Windows)
                .windows
            #elseif canImport(Darwin)
                .macOS
            #else
                .linux
            #endif
        }
    }
#endif
