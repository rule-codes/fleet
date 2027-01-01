#if Command
    package import Git
    package import Git_Client
    package import Fleet
    import Fleet_Checkout

    extension Fleet.Application.Context {
        package struct Work: Sendable, Equatable {
            package let targets: [Swift.String]
            package let kinds: [Fleet::Fleet.Source.Kind]
            package let paths: [Swift.String]
            package let line: Swift.String
        }
    }

    extension Fleet.Application.Context.Work {
        package init(
            targets: [Swift.String],
            kinds: [Swift.String],
            place: Fleet.Application.Context.Place,
            among known: [Swift.String],
            git: Git.Client = .init()
        ) throws(Fleet::Fleet.Error) {
            var stated: [Fleet::Fleet.Source.Kind] = []
            for kind in kinds {
                guard let known = Fleet::Fleet.Source.Kind(rawValue: kind) else {
                    let names = Fleet::Fleet.Source.Kind.allCases.map(\.rawValue).joined(separator: ", ")
                    throw .configuration("--kind \(kind) is no kind of file; it is one of \(names)")
                }
                stated.append(known)
            }
            guard targets.isEmpty, kinds.isEmpty, place.paths.isEmpty else {
                self.init(
                    targets: targets,
                    kinds: stated,
                    paths: place.paths.map(place.inside),
                    from: "as stated"
                )
                return
            }
            var why = "no Swift file differs from where the branch left origin/main"
            var elsewhere: Swift.Set<Swift.String> = []
            var others: Swift.String { elsewhere.sorted().joined(separator: ", ") }
            do throws(Fleet::Fleet.Error) {
                let changed = try Fleet.Application.Lint.Comparison(at: place.root, git: git).files
                let own = changed.filter { path in
                    let package = place.package(changed: path)
                    if let package, package != place.folder { elsewhere.insert(package) }
                    return package == place.folder
                }
                guard own.isEmpty else {
                    let files = own.count == 1 ? "the 1 Swift file that differs" : "the \(own.count) Swift files that differ"
                    let source = "read from \(files) from where the branch left origin/main"
                    self.init(
                        targets: [],
                        kinds: [],
                        paths: own,
                        from: elsewhere.isEmpty ? source : "\(source) (others changed in the packages \(others))"
                    )
                    return
                }
            } catch {
                why = "the changed files are not known (\(error))"
            }
            if !elsewhere.isEmpty { why = "the only changed Swift files are in other packages: \(others)" }
            self.init(
                targets: [],
                kinds: [],
                paths: [],
                line: "Work: nothing stated, and \(why), so this is for every kind of file. State the work with the paths you will write, "
                    + "--target <name> or --kind manifest|source|test."
                    + (known.isEmpty ? "" : " Targets: \(known.joined(separator: ", ")).")
            )
        }

        private init(targets: [Swift.String], kinds: [Fleet::Fleet.Source.Kind], paths: [Swift.String], from source: Swift.String) {
            let read = paths.map { Fleet::Fleet.Checkout.Place(.init($0)) }
            let targets = Swift.Set(targets + read.compactMap(\.target)).sorted()
            let known = Swift.Set(kinds + read.compactMap(\.kind))
            let kinds = Fleet::Fleet.Source.Kind.allCases.filter(known.contains)
            self.init(
                targets: targets,
                kinds: kinds,
                paths: paths,
                line: "Work, \(source): "
                    + (targets.isEmpty ? "no target" : "target \(targets.joined(separator: ", "))") + "; "
                    + (kinds.isEmpty ? "every kind of file" : "kind \(kinds.map(\.rawValue).joined(separator: ", "))") + "."
            )
        }
    }
#endif
