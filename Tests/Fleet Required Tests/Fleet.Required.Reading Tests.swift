#if Command
    import Compiler
    import Compiler_Symbol_Graph
    import Fleet
    import Fleet_Required
    import Testing
    import Text

    @Suite struct `Fleet.Required.Reading Tests` {
        static let cases = ["case href(Href.Value)", "case target(Target.Value)", "case both(href: Href.Value, target: Target.Value)"]

        static func owed(
            _ body: Swift.String,
            name: Swift.String = "href",
            type: Swift.String = "Href.Value?",
            cases: [Swift.String] = cases,
            aliases: [Swift.String] = []
        ) -> Swift.Bool {
            typealias Package = `Fleet.Required.Package Tests`
            let element = Package.symbol("s:3Kit7ElementV", "struct", "Element", line: 1)
            let enumeration = Package.symbol(
                "s:3Kit13ConfigurationO",
                "enum",
                "Element.Configuration",
                line: 1,
                declaration: "enum Configuration"
            )
            let members = cases.enumerated().map { index, declaration in
                Package.symbol(
                    "s:3Kit13ConfigurationO\(index)",
                    "enum.case",
                    "Element.Configuration.c\(index)",
                    line: 1,
                    declaration: declaration
                )
            }
            let named = aliases.enumerated().map { index, alias in
                Package.symbol("s:3Kit5alias\(index)", "typealias", alias, line: 1)
            }
            let property = Package.symbol(
                "s:3Kit7ElementV1s",
                "property",
                "Element.configuration",
                line: 2,
                declaration: "var configuration: Configuration"
            )
            let member = Package.symbol(
                "s:3Kit7ElementV1m",
                "property",
                "Element.\(name)",
                line: 5,
                declaration: "var \(name): \(type) { get }"
            )
            let report = Package.report(
                [
                    Package.file:
                        "struct Element {\n    var configuration: Configuration\n}\nextension Element {\n    var \(name): \(type) {\n\(body)\n    }\n}"
                ],
                [element, enumeration, property, member] + members + named,
                [property, member].map { Package.of($0.identifier, element.identifier) }
                    + members.map { Package.of($0.identifier, enumeration.identifier) }
            )
            return report.obligations.contains { $0.declaration == "Element.\(name)" && $0.kind == .example }
        }

        @Test(arguments: [
            "switch configuration {\ncase .href(let href): return href\ncase .both(let href, _): return href\ncase .target: return nil\n}",
            "switch self.configuration {\ncase let .href(value): value\ncase .both(href: let value, target: _): value\ndefault: nil\n}",
        ])
        func `a property that reads back what the cases hold owes no example`(body: Swift.String) {
            #expect(!Self.owed(body))
        }

        @Test(arguments: [
            "switch configuration {\ncase .href(let href): return href\ncase .both: return nil\ncase .target: return nil\n}",
            "switch configuration {\ncase .href(let href): return href.lowercased()\ncase .both(let href, _): return href\ncase .target: return nil\n}",
            "switch configuration {\ncase .href(let href): return join(href)\ncase .both(let href, _): return href\ncase .target: return nil\n}",
            "switch configuration {\ncase .href(let href) where ready: return href\ncase .both(let href, _): return href\ndefault: return nil\n}",
            "switch configuration {\ncase .href(let href): return href\ncase .both(let href, _): return href\ncase .target: return fallback\n}",
            "switch other() {\ncase .href(let href): return href\ncase .both(let href, _): return href\ncase .target: return nil\n}",
        ])
        func `a property that changes, drops or invents a value owes its example`(body: Swift.String) {
            #expect(Self.owed(body))
        }

        @Test(arguments: [
            ["case href(Href.Value)", "case target(Href.Value)"],
            ["case href(Href.Value)", "case target(Value)"],
            ["case href(Href.Value)", "case target((Href.Value, Int))"],
        ])
        func `a property that takes one of two cases that may hold one type owes its example`(cases: [Swift.String]) {
            let body = "switch configuration {\ncase .href(let href): return href\ncase .target: return nil\n}"
            #expect(Self.owed(body, cases: cases))
        }

        @Test func `a property that takes one of two values of one type in a case owes its example`() {
            let body = "switch configuration {\ncase .both(let href, _): return href\n}"
            #expect(Self.owed(body, cases: ["case both(Href.Value, Href.Value)"]))
            #expect(!Self.owed(body, type: "Href.Value", cases: ["case both(Href.Value, Target.Value)"]))
        }

        @Test func `another name for the type, or a type no case holds, owes its example`() {
            let body = "switch configuration {\ncase .href(let href): return href\ncase .both(let href, _): return href\ncase .target: return nil\n}"
            #expect(Self.owed(body, aliases: ["Target.Value"]))
            #expect(Self.owed(body, type: "Int?"))
        }

        @Test(arguments: [
            "guard case .href(let href) = configuration else { return nil }\nreturn href",
            "if case .href(let href) = configuration { return href }\nreturn nil",
        ])
        func `a condition reads back the one case that holds the type`(body: Swift.String) {
            #expect(!Self.owed(body, cases: ["case href(Href.Value)", "case target(Target.Value)"]))
            #expect(Self.owed(body))
        }

        @Test func `a stored truth is read back, a truth given for another case is chosen`() {
            let cases = ["case boolean(Bool)", "case file(String)"]
            let read = "switch configuration {\ncase .boolean(let include): return include\ncase .file: return nil\n}"
            let chosen = "switch configuration {\ncase .boolean(let include): return include\ncase .file: return true\n}"
            #expect(!Self.owed(read, name: "include", type: "Bool?", cases: cases))
            #expect(Self.owed(chosen, name: "shouldInclude", type: "Bool", cases: cases))
        }

        @Test(arguments: [
            "if case .file = configuration { return true }\nreturn false",
            "if case .file = self { true } else { false }",
            "guard case .file = configuration else { return false }\nreturn true",
            "switch configuration {\ncase .file: true\ncase .string, .none: false\n}",
            "switch configuration {\ncase .file(_): return true\ndefault: return false\n}",
        ])
        func `a property that says which case a value is owes no example`(body: Swift.String) {
            #expect(!Self.owed(body, name: "isFile", type: "Bool"))
        }

        @Test(arguments: [
            "if case .string = configuration { return true }\nreturn false",
            "if case .file = configuration { return false }\nreturn true",
            "if case .file = configuration, ready { return true }\nreturn false",
            "guard case .file = configuration else { return true }\nreturn false",
            "switch configuration {\ncase .file, .string: true\ndefault: false\n}",
            "switch configuration {\ncase .string: false\ndefault: true\n}",
            "if case .file = other() { return true }\nreturn false",
        ])
        func `a property that says something else about a case owes its example`(body: Swift.String) {
            #expect(Self.owed(body, name: "isFile", type: "Bool"))
        }
    }
#endif
