#if Command
    import Git
    import Rule
    import Rule_Index

    extension Rule.Required {
        struct Part {
            let file: Git::Git.Path
            let span: Span
            let occurrences: [Rule.Index.Occurrence]
        }
    }

    extension Rule.Required.Part {
        var uses: [Rule.Index.Occurrence] { occurrences.filter { span.holds($0.line) && !$0.roles.contains(.definition) } }
    }
#endif
