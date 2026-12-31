#if Command
    internal import Source
    internal import Source_Swift
    internal import Source_Swift_Conformance
    import File_System
    import Fleet

    extension Fleet.Application.Conformances {
        static func written(
            _ changes: [Source::Source.Swift.Conformance.Change],
            root: Swift.String,
            files: [File.Path],
            traited: Swift.Bool
        ) async throws(Fleet::Fleet.Error) -> [Source::Source.Swift.Conformance.Change: Swift.String] {
            var originals: [File.Path: Swift.String] = [:]
            for file in files {
                originals[file] = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(root)/\(file)"))
            }
            let writer = Writer(root: root, originals: originals, traited: traited)
            if let failure = try await writer.proof([]) {
                let why = "the package does not pass before the change: \(failure)"
                return changes.reduce(into: [:]) { $0[$1] = why }
            }
            let settled = try await Source::Source.Swift.Conformance.settled(changes) { tried async throws(Fleet::Fleet.Error) in
                try await writer.proof(tried)
            }
            try await writer.apply(settled.kept)
            return settled.refused
        }
    }

    extension Fleet.Application.Conformances {
        struct Writer {
            let root: Swift.String
            let originals: [File.Path: Swift.String]
            let traited: Swift.Bool
        }
    }

    extension Fleet.Application.Conformances.Writer {
        func apply(_ changes: [Source::Source.Swift.Conformance.Change]) async throws(Fleet::Fleet.Error) {
            for (file, original) in originals {
                let text = Source::Source.Swift.Conformance.Change.text(original, file: file, applying: changes)
                try Fleet.Application.Rename.write(text, to: Fleet.Application.Compose.path("\(root)/\(file)"))
            }
        }

        func proof(_ changes: [Source::Source.Swift.Conformance.Change]) async throws(Fleet::Fleet.Error) -> Swift.String? {
            try await apply(changes)
            if traited {
                let build = try await Fleet.Application.Sweep.Lint.run(["swift", "build", "--package-path", root])
                guard build.code == 0 else {
                    let error = Source::Source.Swift.Conformance.Diagnostic.all(in: build.out + "\n" + build.err).first(where: \.error)
                    return "it does not build with its default traits: " + (error.map { "\($0.file):\($0.line): \($0.message)" } ?? Fleet.Application.Conformances.tail(build.err + build.out))
                }
            }
            let test = try await Fleet.Application.Sweep.Lint.run(["swift", "test", "--package-path", root, "--enable-all-traits"])
            if test.code == 0 { return nil }
            let output = test.out + "\n" + test.err
            if output.contains("no tests found") {
                let build = try await Fleet.Application.Sweep.Lint.run(["swift", "build", "--package-path", root, "--enable-all-traits"])
                return build.code == 0 ? nil : "it does not build: " + Fleet.Application.Conformances.tail(build.err + build.out)
            }
            let errors = Source::Source.Swift.Conformance.Diagnostic.all(in: output).filter(\.error)
            if let error = errors.first { return "it does not build: \(error.file):\(error.line): \(error.message)" }
            return "its tests do not pass: " + Fleet.Application.Conformances.tail(output)
        }
    }
#endif
