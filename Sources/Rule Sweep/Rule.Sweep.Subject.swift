#if Command
    package import Rule
    package import Rule_Composition
    package import Sweep

    extension Rule.Sweep {
        package struct Subject: Swift.Sendable, Swift.Equatable {
            package let measured: Sweep::Sweep.Subject

            package init?(_ name: Swift.String, in graph: [Swift.String: Rule.Composition.Plan.Node]) {
                let nodes = graph.mapValues { node in
                    Sweep::Sweep.Node(content: node.content, dependencies: node.dependencies, nested: node.nested, outside: node.outside)
                }
                guard let subject = Sweep::Sweep.Subject(name, in: nodes) else { return nil }
                self.measured = subject
            }
        }
    }

    extension Rule.Sweep.Subject {
        package var content: Swift.String { measured.content }
        package var beneath: [Swift.String: Swift.String] { measured.beneath }
        package var outside: [Swift.String] { measured.outside }

        package func measurement(
            resolved: [Swift.String: Swift.String],
            compiler: Swift.String,
            machine: Swift.String,
            check: Swift.String
        ) -> Sweep::Sweep.Measurement {
            .init(of: measured, resolved: resolved, compiler: compiler, machine: machine, check: check)
        }
    }
#endif
