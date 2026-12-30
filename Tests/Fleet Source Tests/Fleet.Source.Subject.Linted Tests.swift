#if Command
    import Git
    import Fleet
    import Fleet_Source
    import Source_Measurement
    import Testing

    private func bytes(_ text: Swift.String) -> [Swift.UInt8] { Swift.Array(text.utf8) }

    private func subject(_ paths: [Git.Path], root: Swift.String = "/repo") -> Fleet.Source.Subject {
        .init(
            identity: "rule-codes/example@0123456789abcdef0123456789abcdef01234567",
            root: root,
            artifacts: paths.map {
                .init(path: $0, kind: .swift, purpose: .governedSource, provenance: .authored, digest: .init("00"))
            }
        )
    }

    @Test(.tested)
    func `the generated files of a subject are read from its checkout`() throws {
        let root = Fixture.temporaryPath(Fixture.uniqueName())
        defer { try? Fixture.remove(root) }
        let files = [
            "Package.swift": "// swift-tools-version: 6.4\nimport PackageDescription\n",
            "Sources/A/A.swift": "enum A {}\n",
            "Sources/A/Policy.swift": "// swift-format-ignore-file\n// swiftlint:disable all\n\nenum Policy {}\n",
        ]
        for (path, contents) in files {
            let file = Fixture.join(root, path)
            try Fixture.createDirectory(Swift.String(file[..<file.lastIndex(of: "/")!]))
            try Fixture.write(bytes: Swift.Array(contents.utf8), to: file)
        }
        let generated = Fleet.Source.Application.generated(in: subject(files.keys.sorted().compactMap(Git.Path.init(rawValue:)), root: root))
        #expect(generated == ["Sources/A/Policy.swift"])
    }
#endif
