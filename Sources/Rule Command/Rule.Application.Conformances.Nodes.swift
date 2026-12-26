#if Command
    import File_System
    import Rule
    import Rule_Conformance

    extension Rule.Application.Conformances {
        struct Nodes {
            let copy: Swift.String
            let files: [File.Path]
        }
    }

    extension Rule.Application.Conformances.Nodes {
        func found() async throws(Rule::Rule.Error) -> Swift.Set<Rule::Rule.Conformance.Holding> {
            var originals: [File.Path: Swift.String] = [:]
            for file in files {
                originals[file] = try Rule.Application.Rename.text(at: Rule.Application.Compose.path("\(copy)/\(file)"))
            }
            var nodes: Swift.Set<Rule::Rule.Conformance.Holding> = []
            var answered = nodes
            for _ in 0..<12 {
                var placed: [File.Path: [Swift.Int: Rule::Rule.Conformance.Holding]] = [:]
                for (file, original) in originals {
                    let asked = Rule::Rule.Conformance.Holding.asked(in: original, without: answered)
                    placed[file] = asked.lines
                    try Rule.Application.Rename.write(asked.text, to: Rule.Application.Compose.path("\(copy)/\(file)"))
                }
                let build = try await Rule.Application.Sweep.Lint.run(["swift", "build", "--package-path", copy, "--enable-all-traits"])
                let known = answered.count
                var failure: Rule::Rule.Conformance.Diagnostic?
                for diagnostic in Rule::Rule.Conformance.Diagnostic.all(in: build.out + "\n" + build.err) {
                    let file = originals.keys.first { diagnostic.file.description.hasSuffix("/\($0)") }
                    let isNode = diagnostic.message.contains(Rule::Rule.Conformance.Holding.marker)
                    if let holding = file.flatMap({ placed[$0]?[diagnostic.line] }), isNode || diagnostic.error {
                        answered.insert(holding)
                        if isNode { nodes.insert(holding) }
                    } else if diagnostic.error, failure == nil {
                        failure = diagnostic
                    }
                }
                if build.code == 0 {
                    for (file, original) in originals {
                        try Rule.Application.Rename.write(original, to: Rule.Application.Compose.path("\(copy)/\(file)"))
                    }
                    return nodes
                }
                guard answered.count > known else {
                    let why = failure.map { "\($0.file):\($0.line): \($0.message)" } ?? Rule.Application.Conformances.said(build.err + "\n" + build.out)
                    throw .process("the copy that asks which stored types are syntax nodes does not build: \(why)")
                }
            }
            throw .process("the copy that asks which stored types are syntax nodes did not settle in 12 builds")
        }
    }
#endif
