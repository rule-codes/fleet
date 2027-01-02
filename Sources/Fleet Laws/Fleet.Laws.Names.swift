#if Command
    internal import Source
    internal import Source_Swift
    internal import Fleet

    extension Fleet.Laws {
        struct Names {
            let types: Source::Source.Swift.Types
            var protocols: [[Swift.String]: Subject] = [:]
            var hidden: Swift.Set<[Swift.String]> = []
            var requiring: Swift.Set<[Swift.String]> = []
            var refinements: [[Swift.String]: [Reference]] = [:]
            var aliases: [[Swift.String]: [Reference]] = [:]
            var bounds: [[Swift.String]: [Reference]] = [:]
            var declared: Swift.Set<[Swift.String]> = []
            var imported: [[Swift.String]: [Swift.String]] = [:]
        }
    }

    extension Fleet.Laws.Names {
        init(_ files: [Fleet.Laws.Visitor], dependencies: [Fleet.Laws.Visitor], types: Source::Source.Swift.Types) {
            self.init(types: types)
            declared = Swift.Set(files.flatMap(\.declared))
            for alias in dependencies.flatMap(\.aliases) where alias.isPublic && imported[alias.path] == nil { imported[alias.path] = alias.named }
            for file in files {
                for alias in file.aliases { aliases[alias.path, default: []] += alias.targets }
                for bound in file.bounds { bounds[canonical(bound.path), default: []] += bound.references }
                for declared in file.protocols {
                    let path = canonical(declared.path)
                    protocols[path] = .init(name: path.joined(separator: "."), file: file.file, line: declared.line)
                    if !declared.isOpen { hidden.insert(path) }
                    if declared.isRequiring { requiring.insert(path) }
                    refinements[path, default: []] += declared.refinements
                }
            }
            for (path, name) in shown(files.flatMap(\.aliases)) {
                protocols[path] = protocols[path].map { .init(name: name, file: $0.file, line: $0.line) }
            }
        }

        static let markers: Swift.Set<[Swift.String]> = [["AnyObject"], ["BitwiseCopyable"], ["Copyable"], ["Escapable"], ["Sendable"], ["SendableMetatype"]]

        var subjects: [(subject: Fleet.Laws.Subject, isTestable: Swift.Bool)] {
            protocols.filter { !hidden.contains($0.key) && !$0.value.name.split(separator: ".").contains { $0.hasPrefix("_") } }
                .map { path, subject in
                    var seen: Swift.Set<[Swift.String]> = [path]
                    return (subject, isTestable(path, seen: &seen))
                }
        }

        func isTestable(_ path: [Swift.String], seen: inout Swift.Set<[Swift.String]>) -> Swift.Bool {
            if requiring.contains(path) { return true }
            for reference in refinements[path] ?? [] where isTestable(reference, seen: &seen) { return true }
            return false
        }

        func isTestable(_ reference: Fleet.Laws.Reference, seen: inout Swift.Set<[Swift.String]>) -> Swift.Bool {
            guard let path = known(reference) else {
                return !Self.markers.contains(reference.path.first == "Swift" ? Swift.Array(reference.path.dropFirst()) : reference.path)
            }
            guard seen.insert(path).inserted else { return false }
            if protocols[path] != nil { return isTestable(path, seen: &seen) }
            guard let targets = aliases[path] else { return true }
            for target in targets where isTestable(target, seen: &seen) { return true }
            return false
        }

        func shown(_ aliases: [Fleet.Laws.Visitor.Alias]) -> [[Swift.String]: Swift.String] {
            var names: [[Swift.String]: Swift.String] = [:]
            for alias in aliases.sorted(by: { ($0.path.count, $0.path.joined(separator: ".")) < ($1.path.count, $1.path.joined(separator: ".")) }) {
                guard alias.isPublic, !alias.path.contains(where: { $0.hasPrefix("_") }), alias.targets.first?.path.last?.hasPrefix("_") == true,
                    let found = alias.targets.first.flatMap(known), protocols[found] != nil, names[found] == nil
                else { continue }
                names[found] = alias.path.joined(separator: ".")
            }
            return names
        }

        func canonical(_ path: [Swift.String]) -> [Swift.String] {
            var path = local(path)
            for _ in 0..<8 {
                guard let followed = followed(path) else { break }
                path = local(followed)
            }
            return path
        }

        func local(_ path: [Swift.String]) -> [Swift.String] {
            types.canonical(path.joined(separator: ".")).split(separator: ".").map { $0.filter { $0 != "`" } }
        }

        func followed(_ path: [Swift.String]) -> [Swift.String]? {
            for index in path.indices {
                let prefix = Swift.Array(path.prefix(index + 1))
                guard !declared.contains(prefix), let target = imported[prefix], let first = target.first, !target.starts(with: prefix) else { continue }
                var scope = Swift.Array(prefix.dropLast())
                while !scope.isEmpty, !holds(scope + [first]) { scope.removeLast() }
                return scope + target + path.dropFirst(index + 1)
            }
            return nil
        }

        func holds(_ path: [Swift.String]) -> Swift.Bool {
            imported[path] != nil || declared.contains { $0.starts(with: path) }
        }

        func known(_ reference: Fleet.Laws.Reference) -> [Swift.String]? {
            var scope = reference.scope
            repeat {
                let written = scope + reference.path
                for path in [written, canonical(written)] where protocols[path] != nil || aliases[path] != nil || bounds[path] != nil { return path }
            } while scope.popLast() != nil
            return nil
        }

        func protocols(of found: Fleet.Laws.Visitor.Found) -> Swift.Set<Swift.String> {
            var names: Swift.Set<Swift.String> = []
            var seen: Swift.Set<[Swift.String]> = []
            var waiting = found.references
            var owner = found.owner
            repeat { waiting += bounds[canonical(owner)] ?? [] } while owner.popLast() != nil
            while let next = waiting.popLast() {
                guard let path = known(next), seen.insert(path).inserted else { continue }
                if let subject = protocols[path] { names.insert(subject.name) }
                waiting += aliases[path] ?? []
                waiting += bounds[path] ?? []
            }
            return names
        }
    }
#endif
