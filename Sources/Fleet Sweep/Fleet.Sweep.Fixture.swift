#if Command
    package import JSON
    package import Fleet
    internal import Fleet_Policy

    extension Fleet.Sweep {
        package enum Fixture: Swift.Sendable, Swift.Equatable {
            case tests
            case build
            case allocations
            case reports
            case lint
            case hidden
            case places
            case breaks
            case fetch

            package init(check: Swift.String) {
                switch check {
                case "allocations", "validate": self = .allocations
                case "reports", "interface", "readme", "coverage", "conformances", "laws", "standard": self = .reports
                case "lint": self = .lint
                case "hidden", "hops": self = .hidden
                case "traps", "waivers": self = .places
                case "break": self = .breaks
                case Fleet.Sweep.fetch: self = .fetch
                case "embedded", "ios", "tvos", "watchos", "visionos": self = .build
                default: self = .tests
                }
            }
        }
    }

    extension Fleet.Sweep.Fixture {
        package static let name = "must-fail"

        package static let unbuilt = "must-not-build"

        package static let reason = "the package that must fail"

        static let macOS = "27"

        package static let readme = "README-161"

        package static let source = "Sources/Must Fail/Must Fail.swift"
        package static let unnoticed = "1 of 2 changes noticed by no test: Sources/Must Fail/Must Fail.swift:3"

        package static let absent = "999.0.0"

        package static let handwritten = "## By hand"

        package static var imported: [Swift.String] { Fleet.Policy.current.tokens(on: .foundation).sorted() }

        package static let uncovered = "MustFail.never()"

        package static let idle = "MustFail.Laws.idle(_:)"

        package static let kept = "MustFail.Laws.kept(_:)"

        package static let standard = "ietf-rfc-8174"

        package static let open = "section 1 (Introduction): neither shown nor left out"

        package var packages: [Swift.String] {
            self == .reports ? [Self.name, Self.unbuilt, Self.standard] : [Self.name]
        }

        package func files(broken: Swift.Bool) -> [(path: Swift.String, text: Swift.String)] {
            var files = [(path: "Package.swift", text: manifest(Self.name))]
            files.append((path: Self.source, text: source(broken: broken)))
            if self == .tests || self == .reports || self == .breaks {
                files.append((path: "Tests/Must Fail Tests/Must Fail Tests.swift", text: test(broken: broken)))
            }
            if self == .reports { files.append((path: "Tests/Support/MustFail.Laws.swift", text: Self.laws)) }
            switch self {
            case .allocations:
                files.append((path: "README.md", text: broken ? "# Must Fail\n" : "# \(Self.name)\n"))

            case .reports:
                files.append((path: "README.md", text: broken ? "# \(Self.name)\n\n\(Self.handwritten)\n\nA line.\n" : "# \(Self.name)\n"))

            case .fetch:
                files.append((path: "README.md", text: Self.taking(broken ? "exact: \"\(Self.absent)\"" : "from: \"0.1.0\"")))

            case .tests, .build, .lint, .hidden, .places, .breaks:
                break
            }
            return files
        }

        package var earlier: [(path: Swift.String, text: Swift.String)] {
            switch self {
            case .lint: [(path: "README.md", text: "# \(Self.name)\n")]
            case .reports, .tests, .build, .allocations, .hidden, .places, .breaks, .fetch: []
            }
        }

        static func taking(_ requirement: Swift.String) -> Swift.String {
            """
            # \(name)

            ## Install

            - `.package(url: "https://github.com/\(Fleet.organization)/\(name)", \(requirement))`
            - `.product(name: "Must Fail", package: "\(name)")`

            ## Platforms

            - macOS \(macOS)

            """
        }

        package func unbuildable(broken: Swift.Bool) -> [(path: Swift.String, text: Swift.String)] {
            [
                (path: "Package.swift", text: broken ? "// swift-tools-version: 6.4\n\n#error(\"\(Self.reason)\")\n" : manifest(Self.unbuilt)),
                (path: "Sources/Must Fail/Must Fail.swift", text: "public enum MustFail {}\n"),
            ]
        }

        private func manifest(_ name: Swift.String) -> Swift.String {
            var targets = #"        .target(name: "Must Fail"),"#
            if self == .tests || self == .breaks || (self == .reports && name == Self.name) {
                let support = self == .reports
                if support { targets += "\n" + #"        .target(name: "Must Fail Test Support", dependencies: ["Must Fail"], path: "Tests/Support"),"# }
                let taken = support ? #""Must Fail", "Must Fail Test Support""# : #""Must Fail""#
                targets += "\n        .testTarget(name: \"Must Fail Tests\", dependencies: [\(taken)]),"
            }
            return """
                // swift-tools-version: 6.4

                import PackageDescription

                let package = Package(
                    name: "\(name)",
                    platforms: [.macOS(.v\(Self.macOS))],
                    products: [.library(name: "Must Fail", targets: ["Must Fail"])],
                    targets: [
                \(targets)
                    ],
                    swiftLanguageModes: [.v6]
                )

                """
        }

        package static func excludes(broken: Swift.Bool) -> [Fleet.Inventory.Row.Exclusion] {
            (broken ? [] : [.init(what: ["section 1"], reason: "advice", detail: "It says why the document exists.")]) + [
                .init(what: ["section 3", "section 4"], reason: "advice", detail: "They ask nothing of a program.")
            ]
        }

        package static let tagged: [(path: Swift.String, text: Swift.String)] = [
            (
                path: "Package.swift",
                text: """
                // swift-tools-version: 6.4

                import PackageDescription

                let package = Package(
                    name: "\(standard)",
                    platforms: [.macOS(.v27)],
                    products: [.library(name: "Must Show", targets: ["Must Show"])],
                    targets: [
                        .target(name: "Must Show"),
                        .testTarget(name: "Must Show Tests", dependencies: ["Must Show"]),
                    ],
                    swiftLanguageModes: [.v6]
                )

                """
            ),
            (
                path: "Sources/Must Show/Must Show.swift",
                text: """
                public enum MustShow {
                    public static func isKeyword(_ word: Swift.String) -> Swift.Bool { word == "MUST" }
                }

                """
            ),
            (
                path: "Tests/Must Show Tests/Must Show Tests.swift",
                text: """
                import Must_Show
                import Testing

                extension Tag {
                    @Tag static var `section 2`: Self
                }

                @Test(.tags(.`section 2`))
                func `a word has the meaning of the document only in capitals`() {
                    #expect(MustShow.isKeyword("MUST"))
                    #expect(!MustShow.isKeyword("must"))
                }

                """
            ),
        ]

        private static let laws = """
            public import Must_Fail

            extension MustFail {
                public enum Laws {}
            }

            extension MustFail.Laws {
                public static func kept(_ value: some Lawful) -> Swift.Bool { value.value == value.value }
                public static func idle(_ value: some Lawful) -> Swift.Bool { value.value == value.value }
            }

            """

        private func source(broken: Swift.Bool) -> Swift.String {
            switch self {
            case .tests:
                """
                public enum MustFail {
                    public static let broken = \(broken)
                }

                """

            case .build:
                broken ? "#error(\"\(Self.reason)\")\n" : "public enum MustFail {}\n"

            case .breaks:
                """
                public enum MustFail {
                    public static func rows() -> Swift.Int { 2 }
                    public static func columns() -> Swift.Int { 3 }
                }

                """

            case .fetch:
                "public enum MustFail {}\n"

            case .allocations:
                broken
                    ? """
                    public enum MustFail {
                        public static func over() -> Swift.Int {
                            var values: [Swift.Int] = []
                            for index in 0..<1_000 { values.append(index) }
                            return values.count
                        }
                    }

                    """
                    : """
                    public enum MustFail {
                        public static func over() -> Swift.Int { 1_000 }
                    }

                    """

            case .reports:
                broken
                    ? """
                    public struct MustFail {
                        public var value: Swift.Int
                        public init(value: Swift.Int) { self.value = value }
                        public static func never() -> Swift.Int { 1 }
                    }

                    public protocol Lawful {
                        var value: Swift.Int { get }
                    }

                    extension MustFail: Lawful {}

                    """
                    : """
                    public struct MustFail: Swift.Sendable, Swift.Hashable {
                        public var value: Swift.Int
                        public init(value: Swift.Int) { self.value = value }
                        public static func never() -> Swift.Int { 1 }
                    }

                    public protocol Lawful {
                        var value: Swift.Int { get }
                    }

                    extension MustFail: Lawful {}

                    """

            case .lint:
                broken ? "import Foundation\n\npublic enum MustFail {}\n" : "public enum MustFail {}\n"

            case .places:
                broken
                    ? """
                    public final class MustFail: @unchecked Swift.Sendable {
                        public var value = 0
                        public init() {}
                        public static func first(_ values: [Swift.Int]) -> Swift.Int { values.first! }
                    }

                    """
                    : """
                    public enum MustFail {
                        public static func first(_ values: [Swift.Int]) -> Swift.Int? { values.first }
                    }

                    """

            case .hidden:
                broken
                    ? """
                    nonisolated(unsafe) var total = 0

                    public actor MustFail {
                        var value = 0
                        public init() {}
                        public func add() { value += 1 }
                    }

                    public enum Caller {
                        public static func hop(_ held: MustFail) async { await held.add() }

                        public static func read() -> Swift.Int {
                            total += 1
                            return total
                        }
                    }

                    """
                    : """
                    public enum MustFail {
                        public static func read(_ total: Swift.Int) -> Swift.Int { total + 1 }
                    }

                    """
            }
        }

        private func test(broken: Swift.Bool) -> Swift.String {
            if self == .reports {
                let call = broken ? "" : "\n    #expect(MustFail.never() == 1)\n    #expect(MustFail.Laws.idle(MustFail(value: 1)))"
                return """
                    import Must_Fail
                    import Must_Fail_Test_Support
                    import Testing

                    @Test
                    func `the package that must fail`() {
                        #expect(MustFail(value: 1).value == 1)
                        #expect(MustFail.Laws.kept(MustFail(value: 1)))\(call)
                    }

                    """
            }
            if self == .breaks {
                let columns = broken ? "_ = MustFail.columns()" : "#expect(MustFail.columns() == 3)"
                return """
                    import Must_Fail
                    import Testing

                    @Test
                    func `the package that must fail`() {
                        #expect(MustFail.rows() == 2)
                        \(columns)
                    }

                    """
            }
            return """
                import Must_Fail
                import Testing

                @Test
                func `the package that must fail`() {
                    #expect(!MustFail.broken, "\(Self.reason)")
                }

                """
        }

        package static func results(of check: Swift.String) -> Swift.String {
            switch check {
            case "allocations", "validate", "interface", "readme", "coverage", "conformances", "laws", "standard", "lint", "hops", "hidden", "traps", "waivers", "break":
                "\(check)-1.jsonl"

            default: "results.jsonl"
            }
        }

        package func judge(check: Swift.String, results: [JSON], logs: Swift.String) -> (failed: Swift.Bool, detail: Swift.String) {
            let name =
                switch check {
                case "interface": Self.unbuilt
                case "standard": Self.standard
                default: Self.name
                }
            guard let result = results.first(where: { Swift.String($0["name"]) == name }) else {
                return (false, "it has no result")
            }
            let state = Swift.String(result["state"])
            let detail = Swift.String(result["detail"])
            func refused(_ why: Swift.String) -> (failed: Swift.Bool, detail: Swift.String) {
                (false, "\(why): \(state) \(detail)")
            }
            var stated: Swift.Bool { detail.lowercased().contains(Self.reason) || logs.lowercased().contains(Self.reason) }
            switch check {
            case "lint":
                let found = (result["rules"].array ?? []).contains {
                    let rule = Swift.String($0["rule"])
                    return Self.imported.contains { rule.contains($0) } && (Swift.Int($0["findings"]) ?? 0) > 0
                }
                guard found else { return refused("it has no finding of \(Self.imported.joined(separator: ", "))") }

            case "hops":
                guard (Swift.Int(result["switches"]) ?? 0) > 0 else { return refused("no function can change executor") }

            case "hidden":
                guard (Swift.Int(result["hidden"]) ?? 0) > 0 else { return refused("no function reads state it is not given") }

            case "interface":
                guard state != "green", !state.isEmpty else { return refused("its interface was read") }
                guard stated else { return refused("it is refused for another reason") }

            default:
                guard state == "red" else { return refused("it is not red") }
                switch check {
                case Fleet.Sweep.fetch:
                    guard detail.contains(Self.absent) else { return refused("it is red, and not for the version \(Self.absent) that it asks for") }

                case "allocations":
                    guard (Swift.Int(result["over"]) ?? 0) > 0 else { return refused("it is red with no call over its limit") }

                case "validate":
                    guard detail.contains(Self.readme) else { return refused("it is red without \(Self.readme)") }

                case "traps", "waivers":
                    guard detail.contains(Self.source) else { return refused("it is red without a place in \(Self.source)") }

                case "readme":
                    guard detail.contains(Self.handwritten) else { return refused("it is red without \(Self.handwritten)") }

                case "coverage":
                    let never = logs.split(separator: "\n").contains { $0.contains(Self.uncovered) && $0.contains("never executed") }
                    guard never else { return refused("\(Self.uncovered) is not named as never executed") }

                case "break":
                    guard detail.contains(Self.unnoticed) else { return refused("it is red without \(Self.unnoticed)") }

                case "conformances":
                    let missing = logs.split(separator: "\n").contains { $0.contains("\"MustFail\"") && $0.contains("possible and missing") }
                    guard missing else { return refused("no conformance of MustFail is named as possible and missing") }

                case "laws":
                    let lines = logs.split(separator: "\n").filter { $0.contains("\"law\"") }
                    guard lines.contains(where: { $0.contains(Self.idle) && $0.contains("\"never executed\"") }) else {
                        return refused("\(Self.idle) is not named as a law no test runs")
                    }
                    guard lines.contains(where: { $0.contains(Self.kept) && $0.contains("\"executed\"") }) else {
                        return refused("\(Self.kept), which a test runs, is not named as executed")
                    }

                case "standard":
                    guard detail.contains(Self.open) else { return refused("it is red without the part that nothing shows") }
                    guard detail.contains(" 1 shown") else { return refused("the part that a test shows is not shown") }

                default:
                    guard stated else { return refused("it is red for another reason") }
                }
            }
            return (true, "it fails for its stated reason: \(detail)")
        }

        package static func measured(results: [JSON], planned: Swift.Bool) -> Swift.Bool {
            let states = results.map { Swift.String($0["state"]) }
            if states.contains("green") || states.contains("red") { return true }
            let unmeasured = results.contains { result in
                Swift.String(result["state"]) == "notrun" && !Swift.String(result["detail"]).contains(Fleet.Sweep.Outage.unreadable)
            }
            return !planned || !(states.isEmpty || unmeasured)
        }
    }
#endif
