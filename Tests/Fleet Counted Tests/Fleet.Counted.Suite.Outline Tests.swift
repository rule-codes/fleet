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
    }
#endif
