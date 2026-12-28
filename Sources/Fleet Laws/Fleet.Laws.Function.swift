#if Command
    package import Git
    import Product_Macro
    package import Fleet
    package import Fleet_Coverage

    extension Fleet.Laws {
        @Memberwise
        package struct Function: Sendable, Hashable {
            package let name: Swift.String
            package let file: Git.Path
            @Default(0)
            package let line: Swift.Int
            @Default(nil)
            package let body: Fleet.Coverage.Position?
            package var protocols: [Swift.String] = []
        }
    }

    extension Fleet.Laws.Function {
        package func count(in measured: [Fleet.Coverage.Function]) -> Swift.Int? {
            measured.filter { $0.file == file && $0.line == body?.line && $0.column == body?.column }.map(\.count).max()
        }
    }
#endif
