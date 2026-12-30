#if Command
    import Lint
    import Lint_Place
    import Lint_Rule_Test_Support
    import SwiftParser
    import SwiftSyntax
    import Testing

    @testable import Rule_Linter_Rule_Naming

    extension `Lint.Rule Tests` {
        @Suite struct `Naming.Mirror Tests` {
            static let rule = Lint.Rule.`compound identifier`

            static func lines(_ source: Swift::String, _ rule: Lint.Rule) -> [Swift::String] {
                rule.observe(Lint.Source.parsed(from: source, file: "Sources/X/File.swift"), .warning).findings.map { "\($0.location.line)" }
            }

            @Test(arguments: [
                "public let openFile = Glibc.openFile", "public var openFile: Glibc.openFile", "public var openFile: Int { Darwin.openFile }",
                "public func openFile() { Glibc.openFile() }", "public func openFile(a: Musl.openFile) {}", "public func `openFile`() { Glibc.openFile() }",
            ])
            func `a declaration that mirrors the C name it uses keeps that name`(source: Swift::String) {
                #expect(Self.lines("extension A {\n\(source)\n}", Self.rule.`sparing C mirrors`).isEmpty, "\(source)")
            }

            @Test(arguments: [
                "public func openFile() { Glibc.other() }", "public func openFile() { Other.openFile() }", "public func openFile() { make().openFile() }",
                "public func openFile()", "public func openFile() { let a: Other.openFile }", "public func openFile() { let a: [Glibc].openFile }",
            ])
            func `another name, or another module's, spares nothing`(source: Swift::String) {
                #expect(Self.lines("extension A {\n\(source)\n}", Self.rule.`sparing C mirrors`) == ["2"], "\(source)")
            }

            @Test
            func `a type and an alias mirror a C type, what stands in the type's body does not`() {
                let rule = Lint.Rule.`compound type name`
                for kind in ["struct", "enum", "class", "actor"] {
                    #expect(Self.lines("public \(kind) FileStat { let raw: Glibc.FileStat }", rule.`sparing C mirrors`).isEmpty, "\(kind)")
                    #expect(Self.lines("public \(kind) FileStat { let raw: Int }", rule.`sparing C mirrors`) == ["1"], "\(kind)")
                    #expect(Self.lines("public \(kind) FileStat: Glibc.FileStat {\nstruct PathName {}\n}", rule.`sparing C mirrors`) == ["2"], "\(kind)")
                }
                #expect(Naming.Mirror.spans(in: Parser.parse(source: "typealias FileStat = Glibc.FileStat"), converter: Self.converter).count == 1)
                #expect(Naming.Mirror.spans(in: Parser.parse(source: "typealias FileStat = Glibc.Other"), converter: Self.converter).isEmpty)
                #expect(Naming.Mirror.spans(in: Parser.parse(source: "let a = Glibc.a, b = 1"), converter: Self.converter).isEmpty)
                #expect(Naming.Mirror.spans(in: Parser.parse(source: "let (a, b) = Glibc.a"), converter: Self.converter).isEmpty)
            }

            static var converter: SourceLocationConverter { SourceLocationConverter(fileName: "a.swift", tree: Parser.parse(source: "")) }
        }
    }
#endif
