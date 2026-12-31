#if Command
    internal import Package_Manager
    package import Package_Manager_Model
    package import Fleet

    extension Fleet.Composition {
        package struct Stage {
            package let target: Package.Target.Name
            package let members: [Member]
        }
    }

    extension Fleet.Composition.Stage {
        package static let most = 6000

        package static let linked = 3 * most
    }

    extension Fleet.Composition {
        package var stages: [Stage] {
            let named = members.reduce(into: [:]) { $0[$1.name] = $1 }
            var parts: [[Member]] = []
            var part: [Member] = []
            var files = 0
            for member in Self.layers(of: members).joined().compactMap({ named[$0] }) where member.hasSources {
                if files > 0 && member.files > 0 && files &+ member.files > Stage.most {
                    parts.append(part)
                    part = []
                    files = 0
                }
                part.append(member)
                files &+= member.files
            }
            guard !parts.isEmpty else { return [] }
            return (parts + [part]).enumerated().map { .init(target: .init(_unchecked: "Composed Stage \($0 &+ 1)"), members: $1) }
        }
    }

    extension Fleet.Composition {
        package var heavy: [Member] {
            guard !stages.isEmpty else { return [] }
            let named = members.reduce(into: [:]) { $0["\($1.name)"] = $1 }
            return members.filter { member in
                guard !member.tests.isEmpty else { return false }
                var reached: Swift.Set = ["\(member.name)"]
                var next = [member]
                var files = 0
                while let member = next.popLast() {
                    files &+= member.files
                    next += member.dependencies.filter { reached.insert($0).inserted }.compactMap { named[$0] }
                }
                return files > Stage.linked
            }
        }
    }
#endif
