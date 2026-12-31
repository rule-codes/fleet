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
        /// The Swift files of one stage. The memory of `swift build` grows with what one run of it compiles.
        package static let most = 6000
    }

    extension Fleet.Composition {
        package var stages: [Stage] {
            let named = members.reduce(into: [:]) { $0[$1.name] = $1 }
            var parts: [[Member]] = [[]]
            var files = 0
            for member in Self.layers(of: members).joined().compactMap({ named[$0] }) where member.hasSources {
                if files > 0 && member.files > 0 && files + member.files > Stage.most {
                    parts.append([])
                    files = 0
                }
                parts[parts.count - 1].append(member)
                files += member.files
            }
            guard parts.count > 1 else { return [] }
            return parts.enumerated().map { .init(target: .init(_unchecked: "Composed Stage \($0 + 1)"), members: $1) }
        }
    }
#endif
