#if Command
    import Package_Manager_Model
    import Fleet
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Allocations.built Tests` {
        private let object = "/work/pointfreeco-swift-clocks/.build/out/Intermediates.noindex/swift-clocks.build/Release/Clocks.o"

        private func manifest(_ kind: Package.Manifest.Target.Kind) -> Package.Manifest.Evaluation {
            .init(
                name: "swift-clocks",
                toolsVersion: .init(major: 6, minor: 0, patch: 0),
                targets: [.init(name: "Clocks", kind: kind, dependencies: [])]
            )
        }

        @Test
        func `a package's objects are those of its manifest's name, whatever its directory is called`() throws {
            #expect(try Fleet.Application.Allocations.built(manifest(.regular), objects: [object]) == "swift-clocks")
        }

        @Test
        func `a release build with no object of a library package is refused, not counted as no function`() {
            #expect(throws: Fleet.Error.self) {
                try Fleet.Application.Allocations.built(manifest(.regular), objects: ["/b/out/Intermediates.noindex/other.build/Release/Other.o"])
            }
        }

        @Test
        func `a package without a library target needs no object`() throws {
            #expect(try Fleet.Application.Allocations.built(manifest(.test), objects: []) == "swift-clocks")
        }
    }
#endif
