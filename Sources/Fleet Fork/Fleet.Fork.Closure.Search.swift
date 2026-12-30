#if Command
    internal import Fleet

    extension Fleet.Fork.Closure {
        struct Search {
            let root: Upstream
            let stated: Swift.Set<Upstream>
            let package: (Upstream) -> Package?
            let fork: (Upstream) -> Swift.String?
            var packages: [Upstream: Package?] = [:]
            var surfaces: [Upstream: Surface] = [:]
            var names: [Upstream: Swift.Set<Swift.String>] = [:]
            var relations: [Upstream: [(upstream: Upstream, use: Use)]] = [:]
            var forks: [Upstream: Swift.Set<Upstream>] = [:]
            var uses: [Upstream: Use] = [:]
            var order: [Upstream] = []

            init(
                root: Upstream,
                stated: Swift.Set<Upstream>,
                package: @escaping (Upstream) -> Package?,
                fork: @escaping (Upstream) -> Swift.String?
            ) {
                self.root = root
                self.stated = stated
                self.package = package
                self.fork = fork
            }
        }
    }

    extension Fleet.Fork.Closure.Search {
        typealias Closure = Fleet.Fork.Closure

        mutating func read(_ node: Closure.Upstream) -> Closure.Package? {
            if let known = packages[node] { return known }
            let found = Closure.reason(node) == nil ? package(node) : nil
            packages[node] = .some(found)
            return found
        }

        private mutating func surface(_ node: Closure.Upstream, of package: Closure.Package) -> Closure.Surface {
            if let known = surfaces[node] { return known }
            let found = Closure.Surface(package.library)
            surfaces[node] = found
            return found
        }

        private mutating func published(_ node: Closure.Upstream, of package: Closure.Package) -> Swift.Set<Swift.String> {
            if let known = names[node] { return known }
            let surface = surface(node, of: package)
            names[node] = surface.published
            var found = surface.published
            for edge in Closure.edges(in: package.manifest) {
                guard let other = read(edge.upstream), !other.modules.isDisjoint(with: surface.exported) else { continue }
                found.formUnion(published(edge.upstream, of: other))
            }
            names[node] = found
            return found
        }

        private mutating func related(_ node: Closure.Upstream) -> [(upstream: Closure.Upstream, use: Closure.Use)] {
            if let known = relations[node] { return known }
            var found: [(upstream: Closure.Upstream, use: Closure.Use)] = []
            if let package = read(node) {
                for edge in Closure.edges(in: package.manifest) where edge.upstream != node {
                    found.append((edge.upstream, use(of: edge, in: node, package)))
                }
            }
            relations[node] = found
            return found
        }

        private mutating func use(of edge: Closure.Edge, in node: Closure.Upstream, _ user: Closure.Package) -> Closure.Use {
            let other: Closure.Use = edge.need == .library ? .inner(to: node) : .tests(of: node)
            guard let package = read(edge.upstream) else {
                return edge.need == .library ? .noticed(in: node, sign: "links it") : other
            }
            let surface = surface(node, of: user)
            if let sign = surface.sign(of: package.modules, names: published(edge.upstream, of: package)) {
                return .noticed(in: node, sign: sign)
            }
            let imported = surface.files.contains { !package.modules.isDisjoint(with: $0.imports.keys) }
            guard imported || edge.need == .library else { return other }
            return stated.contains(edge.upstream) ? .noticed(in: node, sign: "shows its behaviour, as stated") : .inner(to: node)
        }

        private mutating func originals(_ node: Closure.Upstream) -> Swift.Set<Closure.Upstream> {
            var found: Swift.Set<Closure.Upstream> = [node]
            var queue = [node]
            while let next = queue.popLast() {
                for relation in related(next) where found.insert(relation.upstream).inserted {
                    if case .tests = relation.use {
                        found.remove(relation.upstream)
                    } else {
                        queue.append(relation.upstream)
                    }
                }
            }
            return found
        }

        private mutating func record(_ node: Closure.Upstream, _ use: Closure.Use) {
            guard node != root else { return }
            if let known = uses[node] {
                guard use.strength > known.strength else { return }
                order.removeAll { $0 == node }
            }
            uses[node] = use
            order.append(node)
        }

        @discardableResult
        mutating func settle(_ node: Closure.Upstream) -> Swift.Set<Closure.Upstream> {
            if let known = forks[node] { return known }
            forks[node] = []
            var taken: Swift.Set<Closure.Upstream> = []
            var tests: [Closure.Upstream] = []
            var noticed: [(upstream: Closure.Upstream, use: Closure.Use)] = []
            for (upstream, use) in related(node) {
                switch use {
                case .noticed, .bringing, .brought: noticed.append((upstream, use))
                case .inner, .tested: record(upstream, use)
                case .tests: tests.append(upstream)
                }
            }
            var kept = noticed.filter { Closure.kept[$0.upstream.repository.description.lowercased()] != nil && fork($0.upstream) == nil }
            noticed.removeAll { entry in kept.contains { $0.upstream == entry.upstream } }
            while true {
                let brought = kept.reduce(into: Swift.Set<Closure.Upstream>()) { $0.formUnion(originals($1.upstream)) }
                for (upstream, use) in noticed where !brought.contains(upstream) {
                    taken.formUnion(settle(upstream))
                    if Closure.reason(upstream) == nil { taken.insert(upstream) }
                    record(upstream, use)
                }
                noticed.removeAll { !brought.contains($0.upstream) }
                guard let (upstream, fork) = clash(in: kept.map(\.upstream), with: taken), let use = kept.first(where: { $0.upstream == upstream })?.use
                else { break }
                kept.removeAll { $0.upstream == upstream }
                taken.formUnion(settle(upstream))
                taken.insert(upstream)
                if case .noticed(let user, let sign) = use { record(upstream, .bringing(fork, in: user, sign: sign)) }
            }
            for (upstream, use) in kept { record(upstream, use) }
            for (upstream, _) in noticed {
                if let by = kept.first(where: { originals($0.upstream).contains(upstream) })?.upstream { record(upstream, .brought(by: by, in: node)) }
            }
            let settled = taken
            forks[node] = settled
            taken.insert(node)
            for upstream in tests where Closure.reason(upstream) == nil && fork(upstream) != nil {
                taken.formUnion(settle(upstream))
                taken.insert(upstream)
                record(upstream, .tests(of: node))
            }
            tests.removeAll { taken.contains($0) }
            while let (upstream, brought) = clash(in: tests, with: taken) {
                tests.removeAll { $0 == upstream }
                taken.formUnion(settle(upstream))
                taken.insert(upstream)
                record(upstream, .tested(by: node, bringing: brought))
            }
            for upstream in tests { record(upstream, .tests(of: node)) }
            return settled
        }

        private mutating func clash(
            in tests: [Closure.Upstream],
            with taken: Swift.Set<Closure.Upstream>
        ) -> (upstream: Closure.Upstream, brought: Closure.Upstream)? {
            for upstream in tests where Closure.reason(upstream) == nil {
                let met = originals(upstream).intersection(taken)
                if let brought = met.min(by: { $0.repository.description < $1.repository.description }) { return (upstream, brought) }
            }
            return nil
        }
    }
#endif
