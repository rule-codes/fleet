#if Command
    internal import Source
    internal import Source_Swift
    internal import Source_Swift_Conformance
    import File_System
    import Fleet

    extension Fleet.Application.Conformances {
        struct Nodes {
            let settling: Fleet.Application.Conformances.Settling
            let files: [File.Path]
        }
    }

    extension Fleet.Application.Conformances.Nodes {
        func found() async throws(Fleet::Fleet.Error) -> Swift.Set<Source::Source.Swift.Conformance.Holding> {
            let copy = settling.copy
            var originals: [File.Path: Swift.String] = [:]
            for file in files {
                originals[file] = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(copy)/\(file)"))
            }
            var nodes: Swift.Set<Source::Source.Swift.Conformance.Holding> = []
            var answered = nodes
            while true {
                var placed: [File.Path: [Swift.Int: Source::Source.Swift.Conformance.Holding]] = [:]
                for (file, original) in originals {
                    let asked = Source::Source.Swift.Conformance.Holding.asked(in: original, without: answered)
                    placed[file] = asked.lines
                    try Fleet.Application.Rename.write(asked.text, to: Fleet.Application.Compose.path("\(copy)/\(file)"))
                }
                let build = try await settling.built(everyTrait: true)
                let known = answered.count
                var failure: Source::Source.Swift.Conformance.Diagnostic?
                for diagnostic in Source::Source.Swift.Conformance.Diagnostic.all(in: build.out + "\n" + build.err) {
                    let file = originals.keys.first { diagnostic.file.description.hasSuffix("/\($0)") }
                    let isNode = diagnostic.message.contains(Source::Source.Swift.Conformance.Holding.marker)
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
        }
    }
#endif
