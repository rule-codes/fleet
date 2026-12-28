#if Command
    import Git
    import Fleet
    import Fleet_Index

    extension Fleet.Required {
        struct Part {
            let file: Git::Git.Path
            let span: Span
            let occurrences: [Fleet.Index.Occurrence]
        }
    }

    extension Fleet.Required.Part {
        var uses: [Fleet.Index.Occurrence] { occurrences.filter { span.holds($0.line) && !$0.roles.contains(.definition) } }
    }
#endif
