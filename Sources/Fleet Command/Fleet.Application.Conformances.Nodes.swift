#if Command
    import File_System
    import Fleet
    import Fleet_Conformance

    extension Fleet.Application.Conformances {
        struct Nodes {
            let copy: Swift.String
            let files: [File.Path]
            let scratch: Swift.String
        }
    }

    extension Fleet.Application.Conformances.Nodes {
        func found() async throws(Fleet::Fleet.Error) -> Swift.Set<Fleet::Fleet.Conformance.Holding> {
            var originals: [File.Path: Swift.String] = [:]
            for file in files {
                originals[file] = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(copy)/\(file)"))
            }
            var nodes: Swift.Set<Fleet::Fleet.Conformance.Holding> = []
            var answered = nodes
            for _ in 0..<12 {
                var placed: [File.Path: [Swift.Int: Fleet::Fleet.Conformance.Holding]] = [:]
                for (file, original) in originals {
                    let asked = Fleet::Fleet.Conformance.Holding.asked(in: original, without: answered)
                    placed[file] = asked.lines
                    try Fleet.Application.Rename.write(asked.text, to: Fleet.Application.Compose.path("\(copy)/\(file)"))
                }
                let build = try await Fleet.Application.Sweep.Lint.run(["swift", "build", "--package-path", copy, "--scratch-path", scratch, "--enable-all-traits"])
                let known = answered.count
                var failure: Fleet::Fleet.Conformance.Diagnostic?
                for diagnostic in Fleet::Fleet.Conformance.Diagnostic.all(in: build.out + "\n" + build.err) {
                    let file = originals.keys.first { diagnostic.file.description.hasSuffix("/\($0)") }
                    let isNode = diagnostic.message.contains(Fleet::Fleet.Conformance.Holding.marker)
                    if let holding = file.flatMap({ placed[$0]?[diagnostic.line] }), isNode || diagnostic.error {
                        answered.insert(holding)
                        if isNode { nodes.insert(holding) }
                    } else if diagnostic.error, failure == nil {
                        failure = diagnostic
                    }
                }
                if build.code == 0 {
                    for (file, original) in originals {
                        try Fleet.Application.Rename.write(original, to: Fleet.Application.Compose.path("\(copy)/\(file)"))
                    }
                    return nodes
                }
                guard answered.count > known else {
                    let why = failure.map { "\($0.file):\($0.line): \($0.message)" } ?? Fleet.Application.Conformances.said(build.err + "\n" + build.out)
                    throw .process("the copy that asks which stored types are syntax nodes does not build: \(why)")
                }
            }
            throw .process("the copy that asks which stored types are syntax nodes did not settle in 12 builds")
        }
    }
#endif
