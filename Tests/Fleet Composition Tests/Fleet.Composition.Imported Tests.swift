#if Command
    import Fleet
    import Fleet_Composition
    import Testing

    @Suite
    struct `Fleet.Composition.Imported Tests` {
        @Test
        func `an import reaches as far as it says, and as the manifest says where it says nothing`() {
            let source = """
                @_exported import Whole
                public import Shown
                package import Kept
                import Plain
                public import struct Part.Name
                """
            func reaches(_ unmarked: Fleet.Composition.Imported.Reach) -> [Fleet.Composition.Imported.Reach] {
                Fleet.Composition.Imported.imports(in: source, unmarked: unmarked).map(\.reach)
            }
            #expect(reaches(.hidden) == [.exported, .shown, .hidden, .hidden, .shown])
            #expect(reaches(.shown) == [.exported, .shown, .hidden, .shown, .shown])
            #expect(Fleet.Composition.Imported.imports(in: source, unmarked: .hidden).last?.module == "Part")
        }

        @Test
        func `an import inside a body is none of the file's, and an import of nothing names nothing`() {
            func modules(_ source: Swift.String) -> [Swift.String] { Fleet.Composition.Imported.imports(in: source, unmarked: .hidden).map(\.module) }
            #expect(modules("import A\nfunc f() {\n    import B\n}\nstruct S {\n    import C\n}\n#if D\nimport D\n#endif") == ["A", "D"])
            #expect(modules("import ").allSatisfy { $0.isEmpty })
        }

        @Test
        func `an exported import reaches further than a shown one, and that further than a hidden one`() {
            #expect([Fleet.Composition.Imported.Reach.shown, .exported, .hidden].sorted() == [.hidden, .shown, .exported])
            #expect(!(Fleet.Composition.Imported.Reach.shown < .shown))
        }
    }
#endif
