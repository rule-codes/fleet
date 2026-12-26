#if Command
    internal import Path
    internal import Rule
    internal import Rule_Reason

    extension Rule.Trap.Listing {
        final class Ground {
            private let gathering: Gathering
            private let texts: [Rule.Trap.File: Rule.Trap.Text]
            private let users: [Swift.String: Swift.Set<Swift.Int>]
            private let writers: [Swift.String: Swift.Set<Swift.Int>]
            private let initial: [Rule.Trap.File: [Swift.Int]]
            private var besides: [Swift.Int: Swift.UInt64] = [:]
            private var kepts: [Swift.Int: Swift.UInt64] = [:]
            private var aboves: [Swift.Int: Swift.UInt64?] = [:]

            init(_ gathering: Gathering, texts: [Rule.Trap.File: Rule.Trap.Text]) {
                self.gathering = gathering
                self.texts = texts
                var users: [Swift.String: Swift.Set<Swift.Int>] = [:]
                var writers: [Swift.String: Swift.Set<Swift.Int>] = [:]
                var initial: [Rule.Trap.File: [Swift.Int]] = [:]
                for (number, body) in gathering.bodies.enumerated() where !body.expanded {
                    if body.usr.isEmpty { initial[Self.file(body), default: []].append(number) }
                    guard body.own else { continue }
                    for usr in body.uses {
                        users[usr, default: []].insert(number)
                        for property in gathering.filled[usr] ?? [] { writers[property, default: []].insert(number) }
                    }
                    for usr in body.writes where gathering.index.stored.contains(usr) { writers[usr, default: []].insert(number) }
                }
                for (usr, bodies) in users where gathering.index.declarations[usr]?.requirement ?? false {
                    for member in gathering.index.members(witnessing: usr) { users[member, default: []].formUnion(bodies) }
                }
                self.users = users
                self.writers = writers
                self.initial = initial
            }
        }
    }

    extension Rule.Trap.Listing.Ground {
        func position(_ found: Rule.Trap.Found, in number: Swift.Int) -> Rule.Trap.Site {
            let body = gathering.bodies[number]
            let first = gathering.bodies.firstIndex { $0.package == body.package && $0.file == body.file && $0.start == body.start } ?? number
            return .init(body: first, spot: found.spot)
        }

        static var base: Swift.Int { 16 }

        func base(_ digest: Rule.Reason.Digest) -> Rule.Reason.Digest { .init(Swift.String("\(digest)".prefix(Self.base))) }

        func joined(_ digest: Rule.Reason.Digest, _ above: Swift.UInt64) -> Rule.Reason.Digest {
            let hex = Swift.String(above, radix: 16)
            return .init("\(digest)-\(Swift.String(repeating: "0", count: Self.base - hex.count))\(hex)")
        }

        static func hash(_ texts: [Swift.String]) -> Swift.UInt64 {
            texts.joined(separator: "\u{0}").utf8.reduce(14_695_981_039_346_656_037) { ($0 ^ Swift.UInt64($1)) &* 1_099_511_628_211 }
        }

        func beside(_ number: Swift.Int) -> Swift.UInt64 {
            if let known = besides[number] { return known }
            let read = read(gathering.bodies[number].uses, by: number)
            let hash = Self.hash([whole(number)] + texts(of: read.properties, asked(number).union(read.functions).subtracting([number])))
            besides[number] = hash
            return hash
        }

        func beside(_ number: Swift.Int, reading usrs: Swift.Set<Swift.String>) -> Swift.UInt64 {
            Self.hash([whole(number)] + texts(of: read(usrs, by: number).properties, []))
        }

        func kept(_ number: Swift.Int) -> Swift.UInt64 {
            if let known = kepts[number] { return known }
            let hash = Self.hash([whole(number)] + texts(of: read(gathering.bodies[number].uses, by: number).properties, []))
            kepts[number] = hash
            return hash
        }

        func above(_ number: Swift.Int) -> Swift.UInt64? {
            if let known = aboves[number] { return known }
            let body = gathering.bodies[number]
            var bodies = body.open ? [] : callers(of: number)
            for property in read(body.uses, by: number).properties where gathering.properties[property]?.file.package == body.package {
                let direct = writers[property] ?? []
                bodies.formUnion(direct)
                for writer in direct {
                    let body = gathering.bodies[writer]
                    if !body.open, !body.tests, !body.parameters.isEmpty { bodies.formUnion(callers(of: writer)) }
                }
            }
            bodies.remove(number)
            let texts = bodies.map { "\(around($0))" }.sorted()
            let hash = body.open && bodies.isEmpty ? nil : Self.hash(texts)
            aboves[number] = .some(hash)
            return hash
        }
    }

    extension Rule.Trap.Listing.Ground {
        private static func file(_ body: Rule.Trap.Body) -> Rule.Trap.File { .init(package: body.package, path: body.file) }

        private func whole(_ number: Swift.Int) -> Swift.String {
            let body = gathering.bodies[number]
            guard !body.expanded, let text = texts[Self.file(body)] else { return body.usr }
            return (text.outside(body.start) + [text.quoted(body.start, body.end)]).joined(separator: "\n")
        }

        private func texts(of properties: Swift.Set<Swift.String>, _ functions: Swift.Set<Swift.Int>) -> [Swift.String] {
            Swift.Set(
                properties.compactMap { usr in
                    gathering.properties[usr].flatMap { texts[$0.file]?.property(at: $0.start).joined(separator: "\n") }
                } + functions.map(whole)
            ).sorted()
        }

        private func functions(_ usrs: Swift.Set<Swift.String>, by number: Swift.Int) -> Swift.Set<Swift.Int> {
            let package = gathering.bodies[number].package
            return .init(
                usrs.filter { gathering.properties[$0] == nil }.flatMap { gathering.owners[$0] ?? [] }.filter { gathering.bodies[$0].package == package }
            )
        }

        private func asked(_ number: Swift.Int) -> Swift.Set<Swift.Int> { functions(gathering.bodies[number].asks, by: number) }

        private func read(_ usrs: Swift.Set<Swift.String>, by number: Swift.Int) -> (properties: Swift.Set<Swift.String>, functions: Swift.Set<Swift.Int>) {
            let package = gathering.bodies[number].package
            var read: (properties: Swift.Set<Swift.String>, functions: Swift.Set<Swift.Int>) = ([], [])
            var waiting = Swift.Array(usrs)
            while let usr = waiting.popLast() {
                guard let property = gathering.properties[usr], read.properties.insert(usr).inserted, property.file.package == package else { continue }
                let first = (initial[property.file] ?? []).filter { gathering.bodies[$0].start <= property.start && property.start <= gathering.bodies[$0].end }
                for body in first + (gathering.owners[usr] ?? []) {
                    waiting += gathering.bodies[body].uses
                    read.functions.formUnion(functions(gathering.bodies[body].uses, by: body))
                }
            }
            return read
        }

        private func around(_ number: Swift.Int) -> Swift.UInt64 {
            let fixed = gathering.bodies[number].uses.filter { gathering.properties[$0]?.fixed ?? false }
            let read = read(fixed, by: number)
            return Self.hash([whole(number)] + texts(of: read.properties, asked(number).union(read.functions)))
        }

        private func callers(of number: Swift.Int) -> Swift.Set<Swift.Int> {
            var callers: Swift.Set<Swift.Int> = []
            var waiting = [number]
            while let next = waiting.popLast() {
                let body = gathering.bodies[next]
                for caller in Swift.Set((body.symbols + [body.usr]).flatMap { users[Self.plain($0)] ?? [] }) where callers.insert(caller).inserted {
                    if !gathering.bodies[caller].open { waiting.append(caller) }
                }
            }
            return callers
        }

        private static func plain(_ symbol: Swift.String) -> Swift.String { symbol.hasPrefix("set ") ? Swift.String(symbol.dropFirst(4)) : symbol }
    }
#endif
