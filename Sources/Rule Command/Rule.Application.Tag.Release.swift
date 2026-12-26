#if Command
    import Async_Fanout
    import File_System
    import Package_Manager
    import Package_Manager_Model
    import Rule
    import Rule_Composition
    import Rule_Readme
    import Rule_Sweep
    import Sweep
    import Version

    extension Rule.Application.Tag {
        struct Release: Swift.Sendable, Swift.Equatable {
            var names: [Swift.String]
            var versions: [Swift.String: Version.Semantic]
            var stated: Version.Semantic?
        }
    }

    extension Rule.Application.Tag.Release {
        init(_ arguments: [Swift.String], version text: Swift.String = "") throws(Rule::Rule.Error) {
            let stated = text.isEmpty ? nil : try Self.version(text)
            var names: [Swift.String] = []
            var versions: [Swift.String: Version.Semantic] = [:]
            for argument in arguments {
                let parts = argument.split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false).map(Swift.String.init)
                let version = parts.count == 2 ? try Self.version(parts[1]) : stated
                guard let version else {
                    throw .configuration("\(argument) has no version: write \(argument)@0.1.1, or give --version for every repository that states none")
                }
                names.append(parts[0])
                versions[parts[0]] = version
            }
            self.init(names: try Rule.Application.Tag.names(names), versions: versions, stated: stated)
        }

        static func version(_ text: Swift.String) throws(Rule::Rule.Error) -> Version.Semantic {
            guard let version = Version.Semantic(parsing: text) else {
                throw .configuration("a release names a semantic version, such as 0.1.0, because a manifest names it; \"\(text)\" is none")
            }
            return version
        }

        func pin(
            _ name: Swift.String,
            in listing: Rule.Application.Tag.Listing,
            beneath role: Rule.Application.Tag.Pin.Role = .outside,
            built: Swift.String? = nil
        ) throws(Rule::Rule.Error) -> Rule.Application.Tag.Pin {
            let newest = listing.newest?.version
            guard let version = versions[name] else {
                if let tag = listing.newest { return .init(name: name, sha: "\(tag.head)", role: .released, version: newest) }
                guard role == .row else { return .init(name: name, sha: listing.main, role: role) }
                guard let stated else {
                    throw .configuration("\(name) was never released, and --version gives no first version for it")
                }
                return .init(name: name, sha: built ?? listing.main, version: stated)
            }
            if let tag = listing.tag(version) { return .init(name: name, sha: "\(tag.head)", role: .released, version: version) }
            if let newest, version < newest {
                throw .configuration("\(name) \(version) comes before \(newest), which is released: the next version is made from main")
            }
            return .init(name: name, sha: built ?? listing.main, version: version, earlier: newest)
        }

        static func form(of snapshot: [Rule.Application.Tag.Pin]) -> Sweep::Sweep.Release {
            func versions(_ role: Rule.Application.Tag.Pin.Role) -> [Swift.String: Version.Semantic] {
                Swift.Dictionary(
                    snapshot.compactMap { pin in pin.role == role ? pin.version.map { (pin.name, $0) } : nil },
                    uniquingKeysWith: { first, _ in first }
                )
            }
            return .init(organization: Rule.organization, releasing: versions(.row), released: versions(.released))
        }

        static func known(_ snapshot: [Rule.Application.Tag.Pin]) throws(Rule::Rule.Error) -> [Swift.String: [Version.Semantic]] {
            try Rule.Application.Release.known(
                form(of: snapshot),
                releasing: snapshot.filter { $0.role != .outside && $0.version != nil }.map(\.name)
            )
        }
    }

    extension Rule.Application.Tag.Release {
        static func check(
            _ rows: [Rule::Rule.Composition.Member],
            as form: Sweep::Sweep.Release,
            known: [Swift.String: [Version.Semantic]],
            in fleet: Swift.String,
            into directory: Swift.String
        ) async throws(Rule::Rule.Error) -> [Swift.String: [Swift.String]] {
            Rule.Application.Sweep.remove(directory)
            try Rule.Application.Compose.make(directory)
            let found: [Swift.Result<Form, Rule::Rule.Error>] = await Async.Fanout().map(rows) { row in
                do throws(Rule::Rule.Error) {
                    return .success(
                        try await Rule.Application.Compose.blocking { () throws(Rule::Rule.Error) in
                            try check(row, as: form, in: "\(fleet)/\(row.name)", into: "\(directory)/\(row.name)")
                        }
                    )
                } catch {
                    return .failure(error)
                }
            }
            var forms: [Swift.String: Form] = [:]
            for (row, result) in zip(rows, found) {
                switch result {
                case .success(let found): forms["\(row.name)"] = found
                case .failure(let error): throw error
                }
            }
            let versions = await Rule.Application.Release.tagged(forms.values.flatMap(\.taken), known: known)
            return forms.mapValues { $0.reasons + Rule.Application.Release.refusals(of: $0.taken, versions: versions) }
        }

        private static func check(
            _ row: Rule::Rule.Composition.Member,
            as form: Sweep::Sweep.Release,
            in checkout: Swift.String,
            into directory: Swift.String
        ) throws(Rule::Rule.Error) -> Form {
            try Rule.Application.Compose.make(directory)
            var texts: [Swift.String] = []
            var reasons: [Swift.String] = []
            for file in row.manifests {
                let text = try Rule::Rule.Composition.text(at: try Rule.Application.Compose.path("\(checkout)/\(file)"))
                let released: Swift.String
                do throws(Sweep::Sweep.Release.Error) {
                    released = try form.manifest(text)
                } catch {
                    return .init(taken: [], reasons: ["its manifest cannot name a version: \(error)"])
                }
                try Rule.Application.Compose.write(released, at: "\(directory)/\(file)")
                texts.append(released)
            }
            do throws(Rule::Rule.Error) {
                let readme = try Self.readme(of: "\(row.name)", as: form, in: checkout)
                try Rule.Application.Compose.write(readme, at: "\(directory)/README.md")
            } catch {
                reasons.append("\(error)")
            }
            let target = File.Directory(try Rule.Application.Compose.path(directory))
            let evaluation: Package.Manifest.Evaluation
            do throws(Package.Manager.Error) {
                evaluation = try Package.Manager().evaluation(at: target)
            } catch {
                return .init(taken: [], reasons: reasons + ["SwiftPM cannot read its manifest with the versions: \(error)"])
            }
            return .init(taken: Rule.Application.Release.taken(in: texts, evaluated: evaluation), reasons: reasons)
        }

        static func readme(of name: Swift.String, as form: Sweep::Sweep.Release, in checkout: Swift.String) throws(Rule::Rule.Error) -> Swift.String {
            let version: Version.Semantic
            do throws(Sweep::Sweep.Release.Error) {
                version = try form.version(of: name)
            } catch {
                throw .configuration("\(name) has no version: \(error)")
            }
            return try Rule::Rule.Readme.released(
                try Rule::Rule.Composition.text(at: try Rule.Application.Compose.path("\(checkout)/README.md")),
                as: version,
                repository: .init(owner: form.organization, name: name),
                manifest: .init(try Rule::Rule.Composition.text(at: try Rule.Application.Compose.path("\(checkout)/Package.swift")))
            )
        }
    }
#endif
