#if Command
    internal import Fleet
    internal import Graph

    extension Fleet.Trap.Listing {
        struct Loops {
            private(set) var numbers: [Swift.Int: Swift.Int] = [:]
            private(set) var inner: [Swift.Int: Swift.Set<Fleet.Trap.Spot>] = [:]

            init(_ gathering: Gathering, live: Fleet.Trap.Table<Swift.Bool>, near: [Swift.String: Swift.Set<Swift.String>]) {
                typealias Reaching = (number: Swift.Int, callees: Swift.Set<Swift.Int>)
                var builder = Graph.Sequential<Self, Reaching>.Builder()
                let nodes = gathering.bodies.numbers.reduce(into: [Swift.Int: Graph::Graph.Node<Self>]()) { nodes, number in
                    let calls = live[number] ? gathering.bodies[number].calls : []
                    nodes[number] = builder.allocate((number, .init(calls.flatMap { gathering.reached($0, in: number, near: near) { live[$0] } })))
                }
                let graph = builder.build()
                for (loop, component) in graph.analyze(using: .init { $0.callees.compactMap { nodes[$0] } }).scc().enumerated() {
                    let bodies = component.compactMap { graph[$0] }
                    guard bodies.count > 1 || bodies.contains(where: { $0.callees.contains($0.number) }) else { continue }
                    for body in bodies { numbers[body.number] = loop }
                }
                for (number, loop) in numbers {
                    inner[number] = .init(
                        gathering.bodies[number].calls.filter { call in
                            !gathering.reached(call, in: number, near: near) { numbers[$0] == loop }.isEmpty
                        }.map(\.spot)
                    )
                }
            }
        }
    }

    extension Fleet.Trap.Listing.Loops {
        subscript(_ number: Swift.Int) -> Swift.Int? { numbers[number] }

        func without(_ sites: [Swift.Int: Swift.Set<Fleet.Trap.Spot>]) -> [Swift.Int: Swift.Set<Fleet.Trap.Spot>] {
            sites.reduce(into: [:]) { $0[$1.key] = $1.value.subtracting(Fleet.Trap.every($1.key, of: inner)) }
        }
    }
#endif
