#if Command
    public import Git
    public import Fleet

    extension Fleet.Repository.Policy {
        public enum Vendored {}
    }

    extension Fleet.Repository.Policy.Vendored {
        static let origins: Swift.Set<Swift.String> = ["COMMIT", "REVISION", "SOURCE", "UPSTREAM"]

        static let suites: Swift.Set<Swift.String> = [
            "ACVP", "CAVP", "html5lib-tests", "JSONTestSuite", "test262", "testsuite", "toml-test", "web-platform-tests", "wycheproof",
        ]

        static let holders: Swift.Set<Swift.String> = ["external", "third_party", "thirdparty", "vendor"]

        static let fonts: Swift.Set<Swift.String> = ["otf", "ttf", "woff", "woff2"]

        static let licences = ["copying", "license", "licence", "notice"]

        public static func folders(in tracked: [Git.Path]) -> [Swift.String] {
            var found: Swift.Set<Swift.String> = []
            for path in tracked {
                let name = path.components.suffix(1).joined()
                let directories = path.components.dropLast()
                if let suite = directories.firstIndex(where: { suites.contains(Swift.String($0)) }) {
                    found.insert(directories[...suite].joined(separator: "/"))
                } else if let holder = directories.firstIndex(where: { holders.contains($0.lowercased()) }), holder + 1 < directories.endIndex {
                    found.insert(directories[...(holder + 1)].joined(separator: "/"))
                } else if !directories.isEmpty, origins.contains(name) || isFont(name) {
                    found.insert(directories.joined(separator: "/"))
                }
            }
            return found.sorted()
        }

        public static func findings(in tracked: [Git.Path]) -> [Fleet.Repository.Policy.Index.Finding] {
            let paths = tracked.map(\.description)
            return folders(in: tracked).filter { folder in
                let parent = folder.split(separator: "/").dropLast().joined(separator: "/")
                let beside = folder.split(separator: "/").last.map { (parent.isEmpty ? "" : parent + "/") + $0 + " " }
                return !paths.contains { path in
                    let within = path.hasPrefix(folder + "/") || beside.map { path.hasPrefix($0) } == true
                    guard within, let name = path.split(separator: "/").last?.lowercased() else { return false }
                    return licences.contains { name.contains($0) }
                }
            }
            .map { folder in
                Fleet.Repository.Policy.Index.Finding(
                    code: "NOTICE-002",
                    message: "`\(folder)` holds files from others without their licence file; put the licence file of where they "
                        + "came from in that folder.",
                    refuses: false
                )
            }
        }

        static func isFont(_ name: Swift.String) -> Swift.Bool {
            fonts.contains(name.split(separator: ".").suffix(1).joined().lowercased())
        }
    }
#endif
