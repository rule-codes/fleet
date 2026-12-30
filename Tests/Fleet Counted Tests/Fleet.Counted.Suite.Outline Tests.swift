#if Command
    import Fleet
    import Testing

    @testable import Fleet_Counted

    @Suite struct `Fleet.Counted.Suite.Outline Tests` {
        @Test func `what a hand-written count calls is there without its body`() {
            let text = Fleet.Counted.Suite.Outline.text
            #expect(text.hasPrefix("struct Allocations {\n"))
            #expect(text.contains("static func record(_ call: Swift.String, expected: Swift.UInt, _ body: () -> Swift.Void) { fatalError() }"))
            #expect(text.contains("static func record(_ call: Swift.String, expected: Swift.UInt, _ body: () async -> Swift.Void) { fatalError() }"))
            #expect(!text.contains("import "))
            #expect(!text.contains("throwTyped"))
        }

        @Test func `a generic function keeps its parameters and what they require`() {
            #expect(Fleet.Counted.Suite.Outline.text.contains("static func apart<Value>(_ make: () -> Value) -> Value { fatalError() }"))
            let suite = "struct Allocations { static func both<A, B>(_ a: A, _ b: B) where A: Equatable, B == Int {} }"
            #expect(Fleet.Counted.Suite.Outline.text(of: suite).contains("static func both<A, B>(_ a: A, _ b: B) where A: Equatable, B == Int { fatalError() }"))
        }

        @Test func `the settings of a target become the compiler's arguments`() {
            let settings = [
                ".enableUpcomingFeature(\"ExistentialAny\")", ".enableExperimentalFeature(\"Lifetimes\")", ".strictMemorySafety()",
                ".define(\"FAST\")", ".defaultIsolation(MainActor.self)", ".swiftLanguageMode(.v6)",
            ]
            #expect(
                Fleet.Counted.Suite.Outline.arguments(of: settings) == [
                    "-enable-upcoming-feature", "ExistentialAny", "-enable-experimental-feature", "Lifetimes", "-strict-memory-safety",
                    "-DFAST", "-default-isolation", "MainActor",
                ]
            )
        }

        @Test func `an isolation of none is the compiler's default, and a setting it cannot name is left out`() {
            #expect(Fleet.Counted.Suite.Outline.arguments(of: [".defaultIsolation(nil)", ".unknown(\"A\")", ".define()"]) == ["-D"])
        }

        @Test func `the types a hand-written count names are there, the private ones not`() {
            let lines = Fleet.Counted.Suite.Outline.text.split(separator: "\n")
            #expect(lines.contains("    typealias Amounts = (calls: Swift.UInt, bytes: Swift.UInt)"))
            #expect(!lines.contains { $0.contains("Counted_Count") || $0.contains("least") })
            #expect(lines.last == "}")
        }
    }
#endif
