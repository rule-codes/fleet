#if Command
    import Fleet
    import Git
    import Source_Measurement
    import Testing

    @Suite struct `Fleet.Source.Subject Tests` {
        static func artifact(
            _ path: Git.Path,
            _ kind: Fleet.Source.Artifact.Kind = .swift,
            _ purpose: Fleet.Source.Artifact.Purpose = .governedSource
        ) -> Fleet.Source.Artifact {
            .init(path: path, kind: kind, purpose: purpose, provenance: .authored, digest: .init("00"))
        }

        static let control = artifact("C.swift", .swift, .control(.init(identity: "c", predicate: Fixture.rule, expectation: .clean)))

        static let subject = Fleet.Source.Subject(
            identity: "rule-codes/example",
            root: "/repo",
            artifacts: [control, artifact("B.yml", .configuration, .generatedPolicy), artifact("A.swift")]
        )

        @Test func `the artifacts of a subject are in the order of their paths`() {
            #expect(Self.subject.artifacts.map(\.path) == ["A.swift", "B.yml", "C.swift"])
        }

        @Test func `a control is no governed artifact`() {
            let governed = Self.subject.governed
            #expect(governed.artifacts.map(\.path) == ["A.swift", "B.yml"])
            #expect(governed.identity == "rule-codes/example")
            #expect(governed.root == "/repo")
        }

        @Test func `the paths of a kind are those of its artifacts alone`() {
            #expect(Self.subject.paths(of: .swift) == ["A.swift", "C.swift"])
            #expect(Self.subject.paths(of: .configuration) == ["B.yml"])
        }
    }
#endif
