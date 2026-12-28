#if Command
    import Environment
    import File_System
    import Git
    import Git_Client
    import JSON
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep

    extension Fleet.Application.Sweep {
        struct Pinned: Sendable {
            let heads: [Swift.String: Head]
            let graph: [Swift.String: Fleet::Fleet.Composition.Plan.Node]
            let directory: Swift.String
            var versions: Swift.String? = nil
        }
    }

    extension Fleet.Application.Sweep.Pinned {
        static let file = ".swiftpm/configuration/mirrors.json"

        static let listed = ".swiftpm/configuration/versions.json"

        static let resolved = "Package.resolved"

        static let variable = "SWIFTPM_MIRROR_CONFIG"

        static func environment(naming mirrors: File.Path?) -> [Swift.String: Swift.String] {
            var environment = Environment.read.all()
            environment[variable] = mirrors.map { "\($0)" }
            return environment
        }

        var renames: Fleet::Fleet.Sweep.Renames { Fleet.Application.Sweep.renames(in: heads) }

        func closure(of names: [Swift.String]) -> [Swift.String] {
            var reached: Swift.Set<Swift.String> = []
            var next = names
            while let name = next.popLast() {
                guard heads[name] != nil, reached.insert(name).inserted, let node = graph[name] else { continue }
                next += node.dependencies + node.nested
            }
            return reached.sorted()
        }

        func pin(
            _ root: Swift.String,
            to names: [Swift.String],
            released: Swift.Bool = true,
            site: Swift.String = "https://github.com"
        ) async throws(Fleet::Fleet.Error) {
            let members = closure(of: names).compactMap { name in heads[name].map { (name: name, head: $0) } }
            let renames = renames
            for (name, head) in members {
                try await Fleet.Application.Sweep.fetch(name, at: head, into: directory, site: site)
                if released { try Fleet.Application.Sweep.Form.apply(to: "\(directory)/\(name)", renames: renames) }
            }
            if released { try Fleet.Application.Sweep.Form.rename(in: root, by: renames) }
            let repositories = members.map { "\($0.head.owner)/\($0.name)" }
            let mirrors = Fleet.Application.Sweep.Package.Run.mirrors(repositories, in: directory).serialize() + "\n"
            let nested = File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(root)/Tests/Package.swift"))
            for package in nested ? [root, "\(root)/Tests"] : [root] {
                try Fleet.Application.Compose.make("\(package)/.swiftpm/configuration")
                try Fleet.Application.Compose.write(mirrors, at: "\(package)/\(Self.file)")
                guard let versions else { continue }
                try Fleet.Application.Compose.write(versions, at: "\(package)/\(Self.listed)")
                try Fleet.Application.Compose.write(versions, at: "\(package)/\(Self.resolved)")
            }
        }

        func unpin(_ root: Swift.String) throws(Fleet::Fleet.Error) {
            for package in [root, "\(root)/Tests"] { Fleet.Application.Sweep.remove("\(package)/\(Self.file)") }
            guard versions != nil else { return }
            for package in [root, "\(root)/Tests"] { Fleet.Application.Sweep.remove("\(package)/\(Self.listed)") }
            for file in [Self.resolved, "Tests/\(Self.resolved)"].compactMap(Git.Path.init(rawValue:)) {
                Fleet.Application.Sweep.remove("\(root)/\(file)")
                let path = try Fleet.Application.Compose.path(root)
                let text: Swift.String?
                do throws(Git.Client.Error) {
                    let client = Git.Client()
                    text = try client.contents(of: file, at: try client.head(at: path), in: path).map { Swift.String(decoding: $0, as: Swift.UTF8.self) }
                } catch {
                    throw .repository("cannot put \(file) of \(root) back: \(error)")
                }
                if let text { try Fleet.Application.Compose.write(text, at: "\(root)/\(file)") }
            }
        }

        static func mismatch(
            in checkouts: Swift.String,
            at heads: [Swift.String: Fleet.Application.Sweep.Head],
            mirrors: Swift.String = ""
        ) throws(Fleet::Fleet.Error) -> Swift.String? {
            guard File(try Fleet.Application.Compose.path(checkouts)).stat.isDirectory else { return nil }
            let locations = try Self.locations(beside: checkouts)
            for name in try Fleet.Application.Sweep.Graph.entries(of: checkouts).sorted() {
                guard let head = heads[name], !Self.foreign(locations[name], to: name, of: head.owner) else { continue }
                var want = head.sha
                if !mirrors.isEmpty, File(try Fleet.Application.Compose.path("\(mirrors)/\(name)/.git")).stat.isDirectory {
                    do { want = try Git.Client().head(at: try Fleet.Application.Compose.path("\(mirrors)/\(name)")).description } catch {}
                }
                var got = ""
                do { got = try Git.Client().head(at: try Fleet.Application.Compose.path("\(checkouts)/\(name)")).description } catch {}
                if got != want { return "\(name) is at \(got.prefix(7)), not \(want.prefix(7))" }
            }
            return nil
        }

        private static func locations(beside checkouts: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String: Swift.String] {
            let folder = checkouts.split(separator: "/", omittingEmptySubsequences: false).dropLast().joined(separator: "/")
            let state = "\(folder)/workspace-state.json"
            guard File.System.Stat.exists(at: try Fleet.Application.Compose.path(state)) else { return [:] }
            var locations: [Swift.String: Swift.String] = [:]
            for dependency in try Fleet.Application.Sweep.read(state)["object"]["dependencies"].array ?? [] {
                guard let subpath = Swift.String(dependency["subpath"] as JSON?),
                    let location = Swift.String(dependency["packageRef"]["location"] as JSON?)
                else { continue }
                locations[subpath] = location
            }
            return locations
        }

        private static func foreign(_ location: Swift.String?, to name: Swift.String, of owner: Swift.String) -> Swift.Bool {
            guard var address = location?.lowercased(), address.hasPrefix("https://") else { return false }
            if address.hasSuffix("/") { address.removeLast() }
            if address.hasSuffix(".git") { address.removeLast(4) }
            return address != "https://github.com/\(owner)/\(name)".lowercased()
        }
    }
#endif
