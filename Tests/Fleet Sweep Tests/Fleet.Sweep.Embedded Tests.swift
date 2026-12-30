#if Command
    import JSON
    import Fleet
    import Testing

    @testable import Fleet_Sweep

    @Suite struct `Fleet.Sweep.Embedded Tests` {
        @Test func `a target is left out by each way it can name a product of the compiler`() throws {
            let dump = try JSON.parse(
                #"""
                {"targets": [
                  {"name": "Bare", "type": "regular"},
                  {"name": "Loop", "type": "regular", "dependencies": [{"target": ["Loop", null]}, {"other": []}]},
                  {"name": "Gone", "type": "regular", "dependencies": [{"target": ["Nowhere", null]}]},
                  {"name": "Plain", "type": "regular", "dependencies": [{"product": ["Kit"]}, {"byName": ["Bare", null]}, {"byName": ["Kit", null]}]},
                  {"name": "Unnamed", "type": "regular", "dependencies": [{"product": ["SwiftDiagnostics"]}]},
                  {"name": "Prefixed", "type": "regular", "dependencies": [{"product": ["SwiftSyntaxBuilder", "other"]}]},
                  {"name": "Parsing", "type": "regular", "dependencies": [{"byName": ["SwiftParserDiagnostics", null]}]},
                  {"name": "Packaged", "type": "regular", "dependencies": [{"product": ["Anything", "Swift-Syntax"]}]}
                ]}
                """#
            )
            #expect(Fleet.Sweep.Embedded.targets(of: dump) == ["Bare", "Loop", "Gone", "Plain"])
        }

        @Test func `each product of swift-syntax is one of the compiler's`() {
            for name in [
                "SwiftCompilerPlugin", "SwiftDiagnostics", "SwiftOperators", "SwiftBasicFormat", "SwiftIDEUtils", "SwiftRefactor", "SwiftLexicalLookup",
                "SwiftIfConfig", "SwiftWarningControl", "SwiftSyntaxMacros", "SwiftParser",
            ] {
                #expect(Fleet.Sweep.Embedded.syntax(.init(_unchecked: name)), "\(name)")
            }
            #expect(!Fleet.Sweep.Embedded.syntax(.init(_unchecked: "SwiftNIO")))
        }

        @Test func `a dump without targets builds and runs none`() {
            #expect(Fleet.Sweep.Embedded.targets(of: .null) == [])
            #expect(Fleet.Sweep.Embedded.programs(of: .null) == [])
        }

        @Test func `an import of a test library is found behind any word, and a longer module name is another module`() {
            #expect(Fleet.Sweep.Embedded.imports(test: "@testable @_exported package\timport Testing\n"))
            #expect(Fleet.Sweep.Embedded.imports(test: "internal import XCTest.Something\n"))
            #expect(!Fleet.Sweep.Embedded.imports(test: "import Testing2\nimport XCTest_Support\nimport\npublic\nlet Testing = 1\n"))
        }
    }
#endif
