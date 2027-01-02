#if Command
    package import Cardinal
    package import Text
    import Path
    package import Test
    package import Test_Coverage
    package import Git
    import Product_Macro
    internal import Fleet

    extension Fleet.Laws {
        @Memberwise
        package struct Function: Sendable, Hashable {
            package let name: Swift.String
            package let file: Git.Path
            @Default(0)
            package let line: Swift.Int
            @Default(nil)
            package let body: Text::Text.Location?
            package var protocols: [Swift.String] = []
        }
    }

    extension Fleet.Laws.Function {
        package func count(in measured: [Test::Test.Coverage.Function]) -> Cardinal? {
            measured.filter { $0.file.string == file.description && $0.line == body?.line && $0.column == body?.column }.map(\.count).max()
        }
    }
#endif
