#if Command
    import Git
    import Compiler
    import Compiler_Symbol_Graph
    import Fleet
    import Compiler_Symbol_Index
    import Text

    extension Fleet.Required.Package {
        struct Declared {
            let symbol: Compiler.Symbol
            let file: Git::Git.Path
            let line: Swift.Int
        }
    }
#endif
