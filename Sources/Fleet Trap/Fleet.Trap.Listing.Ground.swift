#if Command
    internal import Source
    internal import Source_Identity
    internal import Path
    internal import Fleet

    extension Fleet.Trap.Listing {
        final class Ground {
            private let gathering: Gathering
            private let texts: [Fleet.Trap.File: Fleet.Trap.Text]
            private let near: [Swift.String: Swift.Set<Swift.String>]
            private let positions: Fleet.Trap.Table<Swift.Int>
            private let users: [Swift.String: Swift.Set<Swift.Int>]
            private let writers: [Swift.String: Swift.Set<Swift.Int>]
            private let initial: [Fleet.Trap.File: [Swift.Int]]
            private let kept: [Fleet.Trap.File: [Swift.String]]
            private let shapes: [Swift.String: [Swift.Int]]
            private let homes: [Swift.String: Swift.Int]
            private let parts: [Swift.String: [Swift.Int]]
            private let names: Fleet.Trap.Table<Swift.String>
            private let demanded: [Swift.String: Swift.Set<Swift.String>]
            private let members: [Swift.String: [Swift.String]]
            private let parents: [Swift.String: Swift.String]
            private let conforms: [Swift.String: Swift.Set<Swift.String>]
            private let kin: [Swift.String: [Swift.Int]]
            private let kinds: Kinds
            private let exposed: Swift.Set<Swift.String>
            private var lenders: Lenders
            private var nexts: [Item: [Item]] = [:]
            private var alls: [Item: (answers: [Item], users: [Item])] = [:]
            private var lines: [Swift.String: [Swift.String: Swift.Set<Swift.String>]] = [:]
            private var hashes: [Swift.Int: Swift.UInt64] = [:]
            private var besides: [Swift.Int: (below: Swift.UInt64, all: Swift.UInt64?, partial: Swift.Bool)] = [:]

            init(
                _ gathering: Gathering,
                texts: [Fleet.Trap.File: Fleet.Trap.Text],
                near: [Swift.String: Swift.Set<Swift.String>],
                exposed: Swift.Set<Swift.String> = []
            ) {
                self.gathering = gathering
                self.exposed = exposed
                self.texts = texts
                self.near = near
                var firsts: [Fleet.Trap.File: [Swift.Int: Swift.Int]] = [:]
                var positions = Fleet.Trap.Table<Swift.Int>(absent: -1)
                var users: [Swift.String: Swift.Set<Swift.Int>] = [:]
                var writers: [Swift.String: Swift.Set<Swift.Int>] = [:]
                var initial: [Fleet.Trap.File: [Swift.Int]] = [:]
                let kinds = Kinds(gathering)
                self.kinds = kinds
                for (number, body) in gathering.bodies.enumerated() {
                    let first = firsts[Self.file(body)]?[body.start] ?? number
                    firsts[Self.file(body), default: [:]][body.start] = first
                    positions.append(first)
                    if body.usr.isEmpty, !body.expanded { initial[Self.file(body), default: []].append(number) }
                    guard body.own else { continue }
                    for usr in body.uses {
                        for answer in [usr] + kinds.answers(to: usr, in: body) { users[answer, default: []].insert(number) }
                        for property in Fleet.Trap.every(usr, of: gathering.filled) { writers[property, default: []].insert(number) }
                    }
                    for usr in body.writes {
                        for answer in [usr] + gathering.answers(to: usr) where gathering.index.stored.contains(answer) || gathering.properties[answer]?.wrappers.isEmpty == false {
                            writers[answer, default: []].insert(number)
                        }
                    }
                }
                self.positions = positions
                self.users = users
                self.writers = writers
                self.initial = initial
                kept = Swift.Dictionary(grouping: gathering.properties.sorted { $0.key < $1.key }) { $0.value.file }.mapValues { $0.map(\.key) }
                let names = Fleet.Trap.Table(gathering.shapes.map { $0.extends ? texts[$0.file]?.name(at: $0.start) ?? $0.name : $0.name }, absent: "")
                self.names = names
                shapes = Swift.Dictionary(grouping: gathering.shapes.numbers) { names[$0] }
                var homes: [Swift.String: Swift.Int] = [:]
                for (number, shape) in gathering.shapes.enumerated() {
                    for member in shape.members { homes[member] = number }
                }
                self.homes = homes
                parts = Swift.Dictionary(grouping: gathering.shapes.numbers) { gathering.shapes[$0].usr }
                var demanded: [Swift.String: Swift.Set<Swift.String>] = [:]
                for (usr, declaration) in gathering.index.declarations where declaration.requirement {
                    for one in gathering.index.protocols where usr.hasPrefix(one) { demanded[one, default: []].insert(declaration.name) }
                }
                self.demanded = demanded
                var members: [Swift.String: [Swift.String]] = [:]
                var parents: [Swift.String: Swift.String] = [:]
                var conforms: [Swift.String: Swift.Set<Swift.String>] = [:]
                for shape in gathering.shapes where shape.own {
                    members[shape.usr, default: []] += shape.members
                    conforms[shape.usr, default: []].formUnion(shape.conforms)
                    for member in shape.members { parents[member] = shape.usr }
                }
                self.members = members
                self.parents = parents
                self.conforms = conforms
                var kin: [Swift.String: [Swift.Int]] = [:]
                var lenders = Lenders()
                for (number, shape) in gathering.shapes.enumerated() where shape.own {
                    if !shape.conforms.isEmpty { for usr in shape.extends ? shape.conforms.union([shape.usr]) : shape.conforms { kin[usr, default: []].append(number) } }
                    if !shape.extends, !Fleet.Trap.every(shape.usr, of: conforms).isSubset(of: Fleet.Trap.Standard.markers) { lenders.add(number, name: shape.name, usr: shape.usr) }
                }
                self.kin = kin
                self.lenders = lenders
            }
        }
    }

    extension Fleet.Trap.Listing.Ground {
        func position(_ found: Fleet.Trap.Found, in number: Swift.Int) -> Fleet.Trap.Site {
            .init(body: positions[number], spot: found.spot)
        }

        static var base: Swift.Int { 16 }

        func base(_ digest: Source::Source.Identity.Digest) -> Source::Source.Identity.Digest { .init(Swift.String("\(digest)".prefix(Self.base))) }

        func joined(_ digest: Source::Source.Identity.Digest, _ above: Swift.UInt64) -> Source::Source.Identity.Digest {
            let hex = Swift.String(repeating: "0", count: Self.base) + Swift.String(above, radix: 16)
            return .init("\(digest)-\(hex.suffix(Self.base))")
        }

        static func hash(_ texts: [Swift.String]) -> Swift.UInt64 {
            texts.joined(separator: "\u{0}").utf8.reduce(14_695_981_039_346_656_037) { ($0 ^ Swift.UInt64($1)) &* 1_099_511_628_211 }
        }

        func values(_ number: Swift.Int) -> Swift.UInt64 {
            if let known = hashes[number] { return known }
            let hash = hash(of: reached([.body(number, entered: true)], .values, from: gathering.bodies[number].module))
            hashes[number] = hash
            return hash
        }

        func beside(_ number: Swift.Int, constant: Swift.Set<Swift.String>?) -> (below: Swift.UInt64, all: Swift.UInt64?, partial: Swift.Bool) {
            if constant == nil, let known = besides[number] { return known }
            let body = gathering.bodies[number]
            let start =
                constant.map { items($0, in: body.package) + shapes(named: words(number), in: body.package, from: body.module) } ?? [.body(number, entered: true)]
            let below = reached(start, .below, from: body.module)
            let answers = (constant ?? []).flatMap { kinds.answers(to: $0, in: body) } + (constant == nil ? [] : lent(body))
            let all = body.own ? reached(start + items(answers, in: body.package), .all, from: body.module) : []
            let beside = (hash(of: below), body.own ? above(below, all) : nil, all.contains(where: isShared))
            if constant == nil { besides[number] = beside }
            return beside
        }

        func exposed(_ number: Swift.Int) -> Swift.Bool {
            var seen: Swift.Set<Swift.Int> = []
            var waiting = [number]
            while let next = waiting.popLast() {
                guard seen.insert(next).inserted else { continue }
                if isShared(.body(next, entered: true)) { return true }
                waiting += callers(of: gathering.bodies[next])
            }
            return false
        }

        private func isShared(_ item: Fleet.Trap.Listing.Item) -> Swift.Bool {
            switch item {
            case .body(let number, let entered): entered && gathering.bodies[number].shared && exposed.contains(gathering.bodies[number].module)
            case .property(let usr): gathering.properties[usr].map { $0.shared && exposed.contains($0.module) } == true
            case .shape: false
            }
        }
    }

    extension Fleet.Trap.Listing.Ground {
        private typealias Item = Fleet.Trap.Listing.Item
        private typealias Depth = Fleet.Trap.Listing.Depth

        private static func file(_ body: Fleet.Trap.Body) -> Fleet.Trap.File { .init(package: body.package, path: body.file) }

        private func above(_ below: Swift.Set<Item>, _ all: Swift.Set<Item>) -> Swift.UInt64? {
            let more = all.subtracting(below)
            return more.isEmpty ? nil : hash(of: more)
        }

        private func hash(of items: Swift.Set<Item>) -> Swift.UInt64 { Self.hash(Swift.Set(items.map(text)).sorted()) }

        private func text(_ item: Item) -> Swift.String {
            switch item {
            case .body(let number, _):
                let body = gathering.bodies[number]
                guard !body.expanded else { return body.usr }
                let text = self.text(of: Self.file(body))
                return ([body.file.description] + text.outside(body.start) + [text.quoted(body.start, body.end)]).joined(separator: "\n")

            case .property(let usr):
                let property = property(usr)
                return ([property.file.path.description] + text(of: property.file).property(at: property.start)).joined(separator: "\n")

            case .shape(let number):
                let shape = gathering.shapes[number]
                return "\(shape.file.path)\n\(text(of: shape.file).shape(at: shape.start)?.text ?? shape.usr)"
            }
        }

        private func words(_ number: Swift.Int) -> Swift.Set<Swift.String> {
            let body = gathering.bodies[number]
            guard !body.expanded else { return [] }
            let text = text(of: Self.file(body))
            return text.words(body.start, body.end).union(text.around(body.start))
        }

        private func reached(_ start: [Item], _ depth: Depth, from module: Swift.String) -> Swift.Set<Item> {
            var seen: Swift.Set<Item> = []
            var waiting = start
            var modules = reach(of: module)
            var held: [Item] = []
            while let item = waiting.popLast() {
                guard !seen.contains(item) else { continue }
                guard depth != .all || modules.contains(self.module(of: item)) else {
                    held.append(item)
                    continue
                }
                seen.insert(item)
                waiting += depth == .values ? values(after: item) : below(item)
                guard depth == .all else { continue }
                let more = beyond(item)
                waiting += more.answers + more.users
                let reach = more.users.reduce(into: Swift.Set<Swift.String>()) { reach, user in reach.formUnion(self.reach(of: self.module(of: user))) }
                if !reach.isSubset(of: modules) {
                    modules.formUnion(reach)
                    waiting += held
                    held = []
                }
            }
            return seen
        }

        private func module(of item: Item) -> Swift.String {
            switch item {
            case .body(let number, _): gathering.bodies[number].module
            case .property(let usr): property(usr).module
            case .shape(let number): gathering.shapes[number].module
            }
        }

        private func values(after item: Item) -> [Item] {
            var numbers: [Swift.Int] = []
            if case .body(let number, _) = item { numbers = [number] }
            if case .property(let usr) = item { numbers = bodies(of: usr) }
            return numbers.flatMap { properties(gathering.bodies[$0].uses) }
        }

        private func below(_ item: Item) -> [Item] {
            if let known = nexts[item] { return known }
            let next: [Item]
            switch item {
            case .body(let number, _):
                let body = gathering.bodies[number]
                next = items(body.uses, in: body.package) + shapes(named: words(number), in: body.package, from: body.module)

            case .property(let usr):
                let property = property(usr)
                let text = text(of: property.file)
                let words = text.words(at: property.start).union(text.around(property.start))
                next = bodies(of: usr).map { .body($0, entered: false) } + shapes(named: words, in: property.file.package, from: property.module)

            case .shape(let number):
                let shape = gathering.shapes[number]
                next = shapes(
                    named: text(of: shape.file).shape(at: shape.start)?.words ?? [],
                    within: text(of: shape.file).around(shape.start),
                    in: shape.file.package,
                    from: shape.module
                )
            }
            nexts[item] = next
            return next
        }

        private func beyond(_ item: Item) -> (answers: [Item], users: [Item]) {
            if let known = alls[item] { return known }
            var answers: [Item] = []
            var users: [Item] = []
            switch item {
            case .body(let number, let entered):
                let body = gathering.bodies[number]
                answers = body.uses.flatMap { items(kinds.answers(to: $0, in: body), in: body.package) }
                answers += items(lent(body), in: body.package)
                if entered {
                    answers += items(siblings(body), in: body.package)
                    users = callers(of: body).map { .body($0, entered: true) }
                }

            case .property(let usr):
                let wrapped = property(usr).wrappers.flatMap { Fleet.Trap.every($0, of: members) }
                    .filter { ["wrappedValue", "projectedValue", "init"].contains(name(of: $0)) }
                answers = items(wrapped, in: property(usr).file.package)
                let writing = Fleet.Trap.every(usr, of: writers).map { Item.body($0, entered: true) }
                if gathering.index.free.contains(usr) { answers += writing } else { users = writing }

            case .shape(let number):
                let usr = gathering.shapes[number].usr
                let kin = Fleet.Trap.every(usr, of: kin)
                answers = kin.map { .shape($0) }
                if gathering.index.protocols.contains(usr) {
                    answers += Swift.Set(kin.map { gathering.shapes[$0].usr }).flatMap { Fleet.Trap.every($0, of: members) }.flatMap { Fleet.Trap.every($0, of: parts) }.map { .shape($0) }
                }
            }
            alls[item] = (answers, users)
            return (answers, users)
        }
    }

    extension Fleet.Trap.Listing.Ground {
        func text(of file: Fleet.Trap.File) -> Fleet.Trap.Text { texts[file] ?? .init("") }

        func reach(of module: Swift.String) -> Swift.Set<Swift.String> { near[module] ?? [module] }

        func name(of usr: Swift.String) -> Swift.String { gathering.index.declarations[usr]?.name ?? "" }

        func property(_ usr: Swift.String) -> Fleet.Trap.Property { gathering.properties[usr] ?? .none }

        private func properties(_ usrs: Swift.Set<Swift.String>) -> [Item] {
            usrs.filter { gathering.properties[$0] != nil }.map { .property($0) }
        }

        private func bodies(of property: Swift.String) -> [Swift.Int] {
            let known = self.property(property)
            return Fleet.Trap.every(known.file, of: initial).filter { gathering.bodies[$0].start <= known.start && known.start <= gathering.bodies[$0].end }
                + Fleet.Trap.every(property, of: gathering.owners)
        }

        private func items(_ usrs: some Swift.Sequence<Swift.String>, in package: Swift.String) -> [Item] {
            usrs.flatMap { usr -> [Item] in
                let shape = gathering.enclosing[usr].flatMap { gathering.shapes[$0].file.package == package ? [Item.shape($0)] : nil } ?? []
                if let property = gathering.properties[usr] { return property.file.package == package ? [.property(usr)] + shape : [] }
                return Fleet.Trap.every(usr, of: gathering.owners).filter { gathering.bodies[$0].package == package }.map { .body($0, entered: false) } + shape
            }
        }

        private func shapes(
            named words: Swift.Set<Swift.String>,
            within around: Swift.Set<Swift.String> = [],
            in package: Swift.String,
            from module: Swift.String
        ) -> [Item] {
            words.flatMap { word in
                Fleet.Trap.every(word, of: shapes).filter { number in
                    let shape = gathering.shapes[number]
                    guard !shape.extends, shape.file.package == package, reach(of: module).contains(shape.module) else { return false }
                    guard let home = homes[shape.usr], !words.contains(names[home]), !around.contains(names[home]) else { return true }
                    return words.union(around).contains { line(of: $0, in: package).contains(names[home]) }
                }.map { .shape($0) }
            }
        }

        private func line(of name: Swift.String, in package: Swift.String) -> Swift.Set<Swift.String> {
            if let known = lines[package]?[name] { return known }
            var line: Swift.Set<Swift.String> = []
            var waiting = [name]
            while let next = waiting.popLast() {
                for number in Fleet.Trap.every(next, of: shapes) where gathering.shapes[number].file.package == package {
                    let shape = gathering.shapes[number]
                    for one in [text(of: shape.file).shape(at: shape.start)].compactMap(\.self).flatMap(\.inherits) where line.insert(one).inserted { waiting.append(one) }
                }
            }
            lines[package, default: [:]][name] = line
            return line
        }

        private func witnesses(of type: Swift.String, _ standard: Swift.Set<Swift.String>) -> [Swift.String] {
            let asked = Fleet.Trap.every(type, of: conforms).subtracting(Fleet.Trap.Standard.markers)
            let names = asked.reduce(into: Swift.Set<Swift.String>()) { names, one in
                names.formUnion(gathering.index.protocols.contains(one) ? Fleet.Trap.every(one, of: demanded) : standard)
            }
            return Fleet.Trap.every(type, of: members).filter { names.contains(name(of: $0)) }
        }

        private func lent(_ body: Fleet.Trap.Body) -> [Swift.String] {
            body.lent.reduce(into: Swift.Set<Swift.Int>()) { $0.formUnion(lenders.shapes(in: $1)) }
                .flatMap { witnesses(of: gathering.shapes[$0].usr, Fleet.Trap.Standard.answered) }
        }

        private func siblings(_ body: Fleet.Trap.Body) -> [Swift.String] {
            guard !body.parameters.isEmpty else { return [] }
            return body.symbols.map(Self.plain).flatMap { symbol -> [Swift.String] in
                guard let type = parents[symbol], witnesses(of: type, Fleet.Trap.Standard.answered).contains(symbol) else { return [] }
                return witnesses(of: type, Fleet.Trap.Standard.bounds).filter { Fleet.Trap.Standard.bounds.contains(name(of: $0)) }
            }
        }

        private func callers(of body: Fleet.Trap.Body) -> Swift.Set<Swift.Int> {
            let names =
                body.usr.isEmpty
                ? Fleet.Trap.every(Self.file(body), of: kept).filter { usr in (body.start <= property(usr).start) && (property(usr).start <= body.end) }
                : body.open ? [] : (body.symbols + [body.usr]).map(Self.plain)
            return names.reduce(into: []) { $0.formUnion(Fleet.Trap.every($1, of: users)) }
        }

        private static func plain(_ symbol: Swift.String) -> Swift.String { symbol.hasPrefix("set ") ? Swift.String(symbol.dropFirst(4)) : symbol }
    }
#endif
