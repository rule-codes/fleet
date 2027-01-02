#if Command
    import Async_Fanout
    import File_System
    import Package_Manager
    import Package_Manager_Model
    import Fleet
    import Fleet_Fanout
    import Fleet_Composition
    import Fleet_Readme
    import Fleet_Sweep
    import Sweep
    import Version

    extension Fleet.Application.Tag {
        struct Release: Swift.Sendable, Swift.Equatable {
            var names: [Swift.String]
            var versions: [Swift.String: Version.Semantic]
            var stated: Version.Semantic?
        }
    }

    extension Fleet.Application.Tag.Release {
        init(_ arguments: [Swift.String], version text: Swift.String = "") throws(Fleet::Fleet.Error) {
            let stated = text.isEmpty ? nil : try Self.version(text)
            var names: [Swift.String] = []
            var versions: [Swift.String: Version.Semantic] = [:]
            for argument in arguments {
                let name = Swift.String(argument.prefix { $0 != "@" })
                let version = name == argument ? stated : try Self.version(Swift.String(argument.dropFirst(name.count + 1)))
                guard let version else {
                    throw .configuration("\(argument) has no version: write \(argument)@0.1.1, or give --version for every repository that states none")
                }
                names.append(name)
                versions[name] = version
            }
            self.init(names: try Fleet.Application.Tag.names(names), versions: versions, stated: stated)
        }

        static func version(_ text: Swift.String) throws(Fleet::Fleet.Error) -> Version.Semantic {
            guard let version = Version.Semantic(parsing: text) else {
                throw .configuration("a release names a semantic version, such as 0.1.0, because a manifest names it; \"\(text)\" is none")
            }
            return version
        }

        func pin(
            _ name: Swift.String,
            in listing: Fleet.Application.Tag.Listing,
            beneath role: Fleet.Application.Tag.Pin.Role = .outside,
            built: Swift.String? = nil
        ) throws(Fleet::Fleet.Error) -> Fleet.Application.Tag.Pin {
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

        static func form(of snapshot: [Fleet.Application.Tag.Pin]) -> Sweep::Sweep.Release {
            func versions(_ role: Fleet.Application.Tag.Pin.Role) -> [Swift.String: Version.Semantic] {
                snapshot.filter { $0.role == role }.reduce(into: [:]) { $0[$1.name] = $1.version }
            }
            return .init(organization: Fleet.organization, releasing: versions(.row), released: versions(.released))
        }

        static func known(_ snapshot: [Fleet.Application.Tag.Pin]) throws(Fleet::Fleet.Error) -> [Swift.String: [Version.Semantic]] {
            try Fleet.Application.Release.known(
                form(of: snapshot),
                releasing: snapshot.filter { $0.role != .outside && $0.version != nil }.map(\.name)
            )
        }
    }

    extension Fleet.Application.Tag.Release {
        static func check(
            _ rows: [Fleet::Fleet.Composition.Member],
            as form: Sweep::Sweep.Release,
            known: [Swift.String: [Version.Semantic]],
            in fleet: Swift.String,
            into directory: Swift.String,
            generating: @escaping Generating = Self.generated
        ) async throws(Fleet::Fleet.Error) -> [Swift.String: [Swift.String]] {
            Fleet.Application.Sweep.remove(directory)
            try Fleet.Application.Compose.make(directory)
            let found: [Swift.Result<Form, Fleet::Fleet.Error>] = await Async.Fanout().map(rows) { row in
                do throws(Fleet::Fleet.Error) {
                    let checkout = "\(fleet)/\(row.name)"
                    let generated = await Self.missing("\(row.name)", as: form, in: checkout, generating: generating)
                    return .success(
                        try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                            try check(row, as: form, in: checkout, into: "\(directory)/\(row.name)", generated: generated)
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
            let versions = await Fleet.Application.Release.tagged(forms.values.flatMap(\.taken), known: known)
            return forms.mapValues { $0.reasons + Fleet.Application.Release.refusals(of: $0.taken, versions: versions) }
        }

        private static func check(
            _ row: Fleet::Fleet.Composition.Member,
            as form: Sweep::Sweep.Release,
            in checkout: Swift.String,
            into directory: Swift.String,
            generated: Swift.Result<Swift.String, Fleet::Fleet.Error>?
        ) throws(Fleet::Fleet.Error) -> Form {
            try Fleet.Application.Compose.make(directory)
            var texts: [Swift.String] = []
            var reasons: [Swift.String] = []
            for file in row.manifests {
                let text = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(checkout)/\(file)"))
                let released: Swift.String
                do throws(Sweep::Sweep.Release.Error) {
                    released = try form.manifest(text)
                } catch {
                    return .init(taken: [], reasons: ["its manifest cannot name a version: \(error)"])
                }
                try Fleet.Application.Compose.write(released, at: "\(directory)/\(file)")
                texts.append(released)
            }
            do throws(Fleet::Fleet.Error) {
                let readme =
                    switch generated {
                    case .success(let text): text
                    case .failure(let error): throw error
                    case nil: try Self.readme(of: "\(row.name)", as: form, in: checkout)
                    }
                try Fleet.Application.Compose.write(readme, at: "\(directory)/README.md")
            } catch {
                reasons.append("\(error)")
            }
            let target = File.Directory(try Fleet.Application.Compose.path(directory))
            let evaluation: Package.Manifest.Evaluation
            do throws(Package.Manager.Error) {
                evaluation = try Package.Manager().evaluation(at: target)
            } catch {
                return .init(taken: [], reasons: reasons + ["SwiftPM cannot read its manifest with the versions: \(error)"])
            }
            return .init(taken: Fleet.Application.Release.taken(in: texts, evaluated: evaluation), reasons: reasons)
        }

        typealias Generating =
            @Sendable (_ repository: Fleet::Fleet.Repository.Slug, _ version: Version.Semantic, _ checkout: Swift.String)
            async throws(Fleet::Fleet.Error) -> Swift.String

        static let generated: Generating = { repository, version, checkout async throws(Fleet::Fleet.Error) in
            let ran = try await Fleet.Application.Sweep.Reports.run(
                Fleet::Fleet.Sweep.Reports.release(
                    rule: Swift.CommandLine.arguments.prefix(1).joined(),
                    repository: repository,
                    version: version
                ),
                in: checkout
            )
            guard ran.code == 0, !ran.out.isEmpty else {
                let reason = ran.err.split(separator: "\n").last.map { Swift.String($0) } ?? "`rule codes readme` ended with \(ran.code)"
                throw .configuration("its README could not be generated: \(reason)")
            }
            return ran.out
        }

        private static func missing(
            _ name: Swift.String,
            as form: Sweep::Sweep.Release,
            in checkout: Swift.String,
            generating: Generating
        ) async -> Swift.Result<Swift.String, Fleet::Fleet.Error>? {
            do throws(Fleet::Fleet.Error) {
                guard !File(try Fleet.Application.Compose.path("\(checkout)/README.md")).stat.isFile else { return nil }
                let version: Version.Semantic
                do throws(Sweep::Sweep.Release.Error) {
                    version = try form.version(of: name)
                } catch {
                    throw .configuration("\(name) has no version: \(error)")
                }
                return .success(try await generating(.init(owner: form.organization, name: name), version, checkout))
            } catch {
                return .failure(error)
            }
        }

        static func readme(of name: Swift.String, as form: Sweep::Sweep.Release, in checkout: Swift.String) throws(Fleet::Fleet.Error) -> Swift.String {
            let version: Version.Semantic
            do throws(Sweep::Sweep.Release.Error) {
                version = try form.version(of: name)
            } catch {
                throw .configuration("\(name) has no version: \(error)")
            }
            return try Fleet::Fleet.Readme.released(
                try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(checkout)/README.md")),
                as: version,
                repository: .init(owner: form.organization, name: name),
                manifest: .init(try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(checkout)/Package.swift")))
            )
        }
    }
#endif
