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
        }
    }

    extension Fleet.Laws.Names {
        init(_ files: [Fleet.Laws.Visitor], types: Source::Source.Swift.Types) {
            self.init(types: types)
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
            types.canonical(path.joined(separator: ".")).split(separator: ".").map(Swift.String.init)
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
