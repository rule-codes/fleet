#if Command
    import Async_Fanout
    import Package_Manager_Model
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep
    import Version

    extension Fleet.Application.Release {
        static func key(_ address: Swift.String) -> Swift.String {
            var key = Swift.Substring(address.lowercased())
            while key.last == "/" { key = key.dropLast() }
            return Swift.String(key.hasSuffix(".git") ? key.dropLast(4) : key)
        }

        static func taken(
            in manifests: [Swift.String],
            evaluated: Package.Manifest.Evaluation
        ) -> [Fleet::Fleet.Composition.Taken] {
            let written = manifests.flatMap(Fleet::Fleet.Composition.Taken.taken)
            let folders = Swift.Set(written.filter { $0.says.hasPrefix("path:") }.compactMap { $0.address.split(separator: "/").last })
            let read = evaluated.dependencies.map(Fleet::Fleet.Composition.Taken.init).filter { taken in
                !taken.says.hasPrefix("path:") || !taken.address.split(separator: "/").suffix(1).contains(where: folders.contains)
            }
            let named = Swift.Set(written.map { key($0.address) })
            var seen: Swift.Set<Swift.String> = []
            return (written + read.filter { !named.contains(key($0.address)) }).filter { seen.insert("\(key($0.address)) \($0.says)").inserted }
        }

        static func refusals(
            of taken: [Fleet::Fleet.Composition.Taken],
            versions: [Swift.String: [Version.Semantic]]
        ) -> [Swift.String] {
            taken.compactMap { taken in
                let named = "its manifest names \(taken.address) by \(taken.says)"
                guard taken.isVersioned else { return "\(named), not by a version" }
                guard let versions = versions[key(taken.address)] else { return "\(named), and the tags of \(taken.address) cannot be read" }
                return taken.isMet(by: versions) ? nil : "\(named), and no tag has that version and no package of this release gets it"
            }
        }

        static func known(_ form: Sweep::Sweep.Release, releasing names: [Swift.String]) throws(Fleet::Fleet.Error) -> [Swift.String: [Version.Semantic]] {
            var known: [Swift.String: [Version.Semantic]] = [:]
            for name in names {
                do throws(Sweep::Sweep.Release.Error) {
                    known[key("https://github.com/\(form.organization)/\(name)")] = [try form.version(of: name)]
                } catch {
                    throw .configuration("\(name) has no version: \(error)")
                }
            }
            return known
        }

        static func tagged(
            _ taken: [Fleet::Fleet.Composition.Taken],
            known: [Swift.String: [Version.Semantic]]
        ) async -> [Swift.String: [Version.Semantic]] {
            var versions = known
            let written: [Swift.String: Swift.String] = taken.filter(\.isVersioned).reduce(into: [:]) { $0[key($1.address)] = $1.address }
            let addresses = written.filter { versions[$0.key] == nil && $0.value.contains("://") }.sorted { $0.key < $1.key }
            let read: [[Version.Semantic]?] = await Async.Fanout(jobs: 8).map(addresses) { _, address in
                do throws(Fleet::Fleet.Error) {
                    let listed = try await Fleet.Application.Sweep.Lint.run(["git", "ls-remote", "--tags", address])
                    return listed.code == 0 ? Self.versions(in: listed.out) : nil
                } catch {
                    return nil
                }
            }
            for ((key, _), found) in zip(addresses, read) { versions[key] = found }
            return versions
        }

        static func versions(in listing: Swift.String) -> [Version.Semantic] {
            Fleet::Fleet.Sweep.Tag.tags(in: listing).compactMap { tag in
                let name = tag.name.hasPrefix("v") ? Swift.String(tag.name.dropFirst()) : tag.name
                return Version.Semantic(parsing: name) ?? Version.Semantic(parsing: "\(name).0")
            }
        }
    }
#endif
