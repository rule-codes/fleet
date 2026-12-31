#if Command
    import Git
    import Fleet
    import Compiler
    import Compiler_Symbol_Graph
    import Compiler_Symbol_Index
    import Text

    extension Fleet.Required {
        struct Part {
            let file: Git::Git.Path
            let span: Span
            let occurrences: [Compiler.Symbol.Index.Occurrence]
        }
    }

    extension Fleet.Required.Part {
        var uses: [Compiler.Symbol.Index.Occurrence] { occurrences.filter { span.holds(Swift.Int(clamping: $0.line.underlying)) && !$0.roles.contains(.definition) } }
    }
#endif
