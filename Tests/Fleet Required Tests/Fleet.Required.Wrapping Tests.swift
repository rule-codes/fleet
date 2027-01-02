#if Command
    import Compiler
    import Compiler_Symbol
    import Fleet
    import Fleet_Required
    import Testing
    import Text

    @Suite struct `Fleet.Required.Wrapping Tests` {
        static let cases = ["case string(String)", "case file(File)"]

        static func owed(
            _ body: Swift.String,
            parameters: Swift.String = "name: String, file: File",
            cases: [Swift.String] = cases,
            declaration: Swift.String = "enum Value",
            aliases: [Swift.String] = []
        ) -> Swift.Bool {
            typealias Package = `Fleet.Required.Package Tests`
            let entry = Package.symbol("s:3Kit5EntryV", "struct", "Entry", line: 1)
            let enumeration = Package.symbol("s:3Kit5ValueO", "enum", "Value", line: 1, declaration: declaration)
            let members = cases.enumerated().map { index, declaration in
                Package.symbol("s:3Kit5ValueO\(index)", "enum.case", "Value.c\(index)", line: 1, declaration: declaration)
            }
            let named = aliases.enumerated().map { index, alias in
                Package.symbol("s:3Kit5alias\(index)", "typealias", alias, line: 1)
            }
            let name = Package.symbol("s:3Kit5EntryV1n", "property", "Entry.name", line: 2, declaration: "let name: String")
            let value = Package.symbol("s:3Kit5EntryV1v", "property", "Entry.value", line: 3, declaration: "let value: Value?")
            let initializer = Package.symbol("s:3Kit5EntryV1i", "init", "Entry.init(_:)", line: 4)
            let report = Package.report(
                [Package.file: "struct Entry {\n    let name: String\n    let value: Value?\n    init(\(parameters)) { \(body) }\n}"],
                [entry, enumeration, name, value, initializer] + members + named,
                [name, value, initializer].map { Package.of($0.identifier, entry.identifier) }
                    + members.map { Package.of($0.identifier, enumeration.identifier) }
            )
            return report.obligations.contains { $0.declaration == "Entry.init(_:)" && $0.kind == .example }
        }

        @Test(arguments: [
            "self.name = name; self.value = .file(file)",
            "self.value = .file(consume file); self.name = name",
        ])
        func `an initializer that wraps a parameter in the one case of its type owes no example`(body: Swift.String) {
            #expect(!Self.owed(body))
        }

        @Test(arguments: [
            "self.name = name; self.value = .string(file)",
            "self.name = name; self.value = .missing(file)",
            "self.name = name; self.value = .file(file.copy())",
            "self.name = name; self.value = .file(file.contents)",
            "self.name = name; self.value = .init(file)",
            "self.name = name; self.value = make(file)",
            "self.name = name; self.other = .file(file)",
            "self.value = .file(file)",
            "self.name = name; self.value = .file(file); self.value = nil",
            "self.name = \"entry\"; self.value = .file(file)",
        ])
        func `an initializer that changes, drops or chooses a value owes its example`(body: Swift.String) {
            #expect(Self.owed(body))
        }

        @Test func `values of one type that could cross owe an example`() {
            let body = "self.name = name; self.value = .string(text)"
            #expect(Self.owed(body, parameters: "name: String, text: String"))
        }

        @Test(arguments: [
            ["case file(File)", "case other(File)"],
            ["case file(File)", "case other(File, Int)"],
            ["case file(File, Int)"],
            ["case file(Data)"],
        ])
        func `a case that is not the one case of the type owes an example`(cases: [Swift.String]) {
            #expect(Self.owed("self.name = name; self.value = .file(file)", cases: cases))
        }

        @Test func `a generic enum, or another name for the type, owes an example`() {
            let body = "self.name = name; self.value = .file(file)"
            #expect(Self.owed(body, declaration: "enum Value<File>"))
            #expect(Self.owed(body, cases: ["case file(File)", "case other(Data)"], aliases: ["Data"]))
        }

        @Test func `a case that holds another name of the parameter's type wraps it`() {
            let body = "self.name = name; self.value = .file(file)"
            #expect(Self.owed(body, cases: ["case file(Handle)"]))
            #expect(!Self.owed(body, cases: ["case file(Handle)"], aliases: ["Handle"]))
        }

        @Test func `a generic type is the same type only with the same arguments`() {
            let body = "self.name = name; self.value = .file(file)"
            let parameters = "name: String, file: Box<File>"
            #expect(!Self.owed(body, parameters: parameters, cases: ["case file(Box<File>)"]))
            #expect(Self.owed(body, parameters: parameters, cases: ["case file(Box<Data>)"]))
        }
    }
#endif
