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

        /// A test program that links more Swift files than this is linked in a run of its own: one of 26,000 files is
        /// 2.4 GB, and `swift build --build-tests` links as many beside each other as it has jobs.
        package static let linked = 3 * most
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
                    files += member.files
                    next += member.dependencies.filter { reached.insert($0).inserted }.compactMap { named[$0] }
                }
                return files > Stage.linked
            }
        }
    }
#endif
