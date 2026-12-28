#if Command
    import Async_Fanout
    import File_System
    import Git
    import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep
    import Version

    extension Fleet.Application.Release {
        struct Derived: Swift.Sendable {
            let steps: [Step]
            let refusals: [Swift.String: [Swift.String]]
        }
    }

    extension Fleet.Application.Release.Derived {
        init(
            _ list: Fleet::Fleet.Sweep.List,
            in root: Swift.String,
            site: Swift.String,
            deriving: Swift.Bool = true
        ) async throws(Fleet::Fleet.Error) {
            let pins = try list.repositories.map { entry throws(Fleet::Fleet.Error) in
                guard entry.owner == Fleet.organization else { throw .configuration("\(entry.name) is not of \(Fleet.organization)") }
                let role: Fleet.Application.Tag.Pin.Role = entry.role == .row ? .row : entry.role == .released ? .released : .outside
                return Fleet.Application.Tag.Pin(name: entry.repository, sha: entry.sha.description, role: role, version: entry.version)
            }
            for pin in pins where pin.role == .row && pin.version == nil {
                throw .configuration("the list gives \(pin.name) no version")
            }
            let fleet = "\(root)/fleet"
            Fleet.Application.Sweep.remove(fleet)
            try Fleet.Application.Compose.make(fleet)
            let rows = pins.filter { $0.role == .row }
            let members = try await Self.members(rows, in: fleet, site: site)
            let form = Fleet.Application.Tag.Release.form(of: pins)
            let known = try Fleet.Application.Tag.Release.known(pins)
            var refusals = try await Fleet.Application.Tag.Release.check(members, as: form, known: known, in: fleet, into: "\(root)/manifests")
            var takes: [Swift.String: Swift.Set<Swift.String>] = [:]
            for member in members { takes["\(member.name)"] = member.remotes(in: Fleet.organization) }
            let released = Swift.Set(pins.filter { $0.role != .outside }.map { $0.name.lowercased() })
            for pin in rows {
                let left = (takes[pin.name.lowercased()] ?? []).filter { !released.contains($0) }.sorted()
                if !left.isEmpty { refusals[pin.name, default: []].append("it takes \(left.joined(separator: ", ")), and the list releases none of them") }
            }
            var steps: [Fleet.Application.Release.Step] = []
            for name in try Self.order(rows.map { $0.name.lowercased() }, takes: takes) {
                guard let pin = rows.first(where: { $0.name.lowercased() == name }), let version = pin.version else { continue }
                let refused = !(refusals[pin.name] ?? []).isEmpty
                let release = deriving && !refused ? try await Self.commit("\(fleet)/\(pin.name)", manifests: "\(root)/manifests/\(pin.name)", as: form) : pin.sha
                steps.append(.init(name: pin.name, version: version.description, sha: pin.sha, release: release))
            }
            self.init(steps: steps, refusals: refusals.filter { !$0.value.isEmpty })
        }

        static func members(
            _ pins: [Fleet.Application.Tag.Pin],
            in fleet: Swift.String,
            site: Swift.String
        ) async throws(Fleet::Fleet.Error) -> [Fleet::Fleet.Composition.Member] {
            let read: [Swift.Result<Fleet::Fleet.Composition.Member, Fleet::Fleet.Error>] = await Async.Fanout(jobs: 8).map(pins) { pin in
                do throws(Fleet::Fleet.Error) {
                    try await Fleet.Application.Sweep.fetch(pin.name, at: .init(sha: pin.sha), into: fleet, site: site)
                    return .success(
                        try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                            try Fleet::Fleet.Composition.Member(checkout: File.Directory(try Fleet.Application.Compose.path("\(fleet)/\(pin.name)")))
                        }
                    )
                } catch {
                    return .failure(error)
                }
            }
            var members: [Fleet::Fleet.Composition.Member] = []
            for result in read {
                switch result {
                case .success(let member): members.append(member)
                case .failure(let error): throw error
                }
            }
            return members
        }

        static func order(_ names: [Swift.String], takes: [Swift.String: Swift.Set<Swift.String>]) throws(Fleet::Fleet.Error) -> [Swift.String] {
            var left = Swift.Set(names)
            var ordered: [Swift.String] = []
            while !left.isEmpty {
                let free = left.filter { (takes[$0] ?? []).isDisjoint(with: left) }.sorted()
                guard !free.isEmpty else { throw .configuration("these take one another: \(left.sorted().joined(separator: ", "))") }
                ordered += free
                left.subtract(free)
            }
            return ordered
        }

        static func commit(_ root: Swift.String, manifests: Swift.String, as form: Sweep::Sweep.Release) async throws(Fleet::Fleet.Error) -> Swift.String {
            for file in try Fleet.Application.Sweep.Form.manifests(in: root) + ["README.md"] {
                guard !file.contains("/") else {
                    let text = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(root)/\(file)"))
                    let released: Swift.String
                    do throws(Sweep::Sweep.Release.Error) { released = try form.manifest(text) } catch { continue }
                    try Fleet.Application.Compose.write(released, at: "\(root)/\(file)")
                    continue
                }
                let text = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(manifests)/\(file)"))
                try Fleet.Application.Compose.write(text, at: "\(root)/\(file)")
            }
            let date = try await git(["-C", root, "show", "--no-patch", "--format=%cI", "HEAD"])
            _ = try await git(["-C", root, "add", "--update"])
            if try await git(["-C", root, "status", "--porcelain", "--untracked-files=no"]).isEmpty { return try await git(["-C", root, "rev-parse", "HEAD"]) }
            let identity = ["-c", "user.name=rule", "-c", "user.email=rule@rule.codes", "-c", "commit.gpgsign=false"]
            _ = try await git(
                identity + ["-C", root, "commit", "--quiet", "--message", "Release form"],
                environment: ["GIT_AUTHOR_DATE=\(date)", "GIT_COMMITTER_DATE=\(date)"]
            )
            return try await git(["-C", root, "rev-parse", "HEAD"])
        }

        static func git(_ arguments: [Swift.String], environment: [Swift.String] = []) async throws(Fleet::Fleet.Error) -> Swift.String {
            let ran = try await Fleet.Application.Sweep.Lint.run(["env"] + environment + ["git"] + arguments)
            guard ran.code == 0 else { throw .repository("git \(arguments.joined(separator: " ")): \(ran.err)") }
            var text = ran.out
            while text.last?.isWhitespace ?? false { text.removeLast() }
            return text
        }
    }
#endif
