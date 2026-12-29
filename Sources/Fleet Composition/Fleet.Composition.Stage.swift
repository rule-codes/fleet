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
        package static let most = 150
    }

    extension Fleet.Composition {
        package var stages: [Stage] {
            let named = members.reduce(into: [:]) { $0[$1.name] = $1 }
            var left = Self.layers(of: members).joined().compactMap { named[$0] }.filter(\.hasSources)[...]
            var stages: [Stage] = []
            while left.count > Stage.most {
                stages.append(.init(target: .init(_unchecked: "Composed Stage \(stages.count + 1)"), members: .init(left.prefix(Stage.most))))
                left = left.dropFirst(Stage.most)
            }
            return stages
        }
    }
#endif
