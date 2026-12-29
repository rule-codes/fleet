#if Command
    import File_System
    import Package_Manager
    import Package_Manager_Model
    import Fleet

    extension Fleet.Application.Break {
        struct Graph {
            let targets: [Swift.String: Package.Manifest.Target]
            let products: [Swift.String: [Swift.String]]
        }
    }

    extension Fleet.Application.Break.Graph {
        init(_ manifest: Package.Manifest.Evaluation) {
            self.init(
                targets: Swift.Dictionary(manifest.targets.map { ("\($0.name)", $0) }) { first, _ in first },
                products: Swift.Dictionary(manifest.products.map { ("\($0.name)", $0.targets.map { "\($0)" }) }) { first, _ in first }
            )
        }

        var code: [Package.Manifest.Target] {
            targets.filter { Self.isCode($0.value) && !$0.key.hasSuffix("Test Support") }.sorted { $0.key < $1.key }.map(\.value)
        }

        static func isCode(_ target: Package.Manifest.Target) -> Swift.Bool { [.regular, .executable, .macro].contains(target.kind) }

        static func path(of target: Package.Manifest.Target) -> Swift.String { target.path.map { "\($0)" } ?? "Sources/\(target.name)" }

        static func of(_ package: Swift.String) async throws(Fleet::Fleet.Error) -> Fleet.Application.Break.Graph {
            .init(
                try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                    let directory = File.Directory(try Fleet.Application.Compose.path(package))
                    do throws(Package.Manager.Error) {
                        return try Package.Manager().evaluation(at: directory)
                    } catch {
                        throw .unmeasured("SwiftPM cannot read the manifest of \(package): \(error)")
                    }
                }
            )
        }

        func reached(from names: some Swift.Sequence<Swift.String>) -> Swift.Set<Swift.String> {
            var reached: Swift.Set<Swift.String> = []
            var waiting = Swift.Array(names)
            while let next = waiting.popLast() {
                if let target = targets[next], reached.insert(next).inserted { waiting += Self.named(by: target) }
            }
            return reached
        }

        func tests(of target: Swift.String, below lower: Self? = nil) -> [Swift.String] {
            targets.filter { _, test in
                test.kind == .test
                    && Self.named(by: test).contains { targets[$0] == nil ? lower?.products[$0]?.contains(target) ?? false : $0 == target }
            }.keys.sorted()
        }

        static func named(by target: Package.Manifest.Target) -> [Swift.String] {
            target.dependencies.map { dependency in
                switch dependency {
                case .product(let name, _): "\(name)"
                case .target(let name): "\(name)"
                case .byName(let name): name
                }
            }
        }
    }
#endif
