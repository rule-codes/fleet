#if Command
    import Fleet

    extension Fleet.Composition {
        struct Graph {
            var edges: [Swift.String: [Swift.String]]

            init(_ members: [Member]) {
                let names = Swift.Set(members.map { "\($0.name)" })
                var edges: [Swift.String: [Swift.String]] = [:]
                for member in members {
                    edges["\(member.name)"] = member.dependencies.intersection(names).sorted()
                }
                self.edges = edges
            }
        }
    }

    extension Fleet.Composition.Graph {

        func components() -> [[Swift.String]] {
            var index: [Swift.String: Swift.Int] = [:]
            var stack: [Swift.String] = []
            var onStack: Swift.Set<Swift.String> = []
            var found: [[Swift.String]] = []
            func lowest(_ name: Swift.String, _ dependencies: [Swift.String]) -> Swift.Int {
                let own = index.count
                var low = own
                index[name] = own
                stack.append(name)
                onStack.insert(name)
                for next in dependencies {
                    if let known = index[next] {
                        if onStack.contains(next) { low = Swift.min(low, known) }
                    } else if let further = edges[next] {
                        low = Swift.min(low, lowest(next, further))
                    }
                }
                guard low == own else { return low }
                var component: [Swift.String] = []
                while let top = stack.popLast() {
                    onStack.remove(top)
                    component.append(top)
                    if top == name { break }
                }
                found.append(component)
                return low
            }
            for (name, dependencies) in edges.sorted(by: { $0.key < $1.key }) where index[name] == nil {
                _ = lowest(name, dependencies)
            }
            return found
        }

        func cycle(through start: Swift.String, within: Swift.Set<Swift.String>) -> [Swift.String] {
            var previous: [Swift.String: Swift.String] = [:]
            var queue = [start]
            var head = 0
            while head < queue.count, let dependencies = edges[queue[head]] {
                let name = queue[head]
                head += 1
                for next in dependencies where within.contains(next) {
                    if next == start {
                        var path = [start]
                        var step: Swift.String? = name
                        while let current = step, current != start {
                            path.append(current)
                            step = previous[current]
                        }
                        return [start] + path.dropFirst().reversed() + [start]
                    }
                    guard previous[next] == nil else { continue }
                    previous[next] = name
                    queue.append(next)
                }
            }
            return [start]
        }
    }
#endif
