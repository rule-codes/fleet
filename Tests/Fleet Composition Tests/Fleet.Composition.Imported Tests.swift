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
    }
#endif
