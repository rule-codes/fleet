#if Command
    import File_System
    import Fleet
    import Fleet_Compare
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep {
        struct Measuring: Sendable {
            let graph: [Swift.String: Fleet::Fleet.Composition.Plan.Node]
            let compiler: Swift.String
            let machine: Swift.String
            let reasons: [Swift.String: Swift.String]

            init(
                graph: [Swift.String: Fleet::Fleet.Composition.Plan.Node],
                version: Swift.String,
                machine: Swift.String,
                reasons: [Swift.String: Swift.String] = [:]
            ) {
                self.graph = graph
                self.reasons = reasons
                self.compiler = Self.compiler(in: version)
                self.machine = machine
            }
        }
    }

    extension Fleet.Application.Sweep.Measuring {
        static func compiler(in text: Swift.String) -> Swift.String {
            text.split(separator: "\n").first { $0.lowercased().contains("swift version") }.map(Swift.String.init) ?? ""
        }

        static func check(
            _ method: Fleet::Fleet.Sweep.Method,
            _ settings: [Swift.String],
            listing: Swift.String = Fleet.Application.Version.listing,
            revisions: [Swift.String: Swift.String] = Fleet.Application.Version.revisions
        ) -> Swift.String {
            let version =
                listing.isEmpty && !method.isSlow
                ? "\(method.rawValue):commit \(Fleet.Application.Version.built)"
                : method.version(listing: listing, revisions: revisions)
            return (settings + [version]).joined(separator: " ")
        }

        static func settings(platform: Swift.String, configuration: Swift.String, defaults: Swift.Bool, untraited: [Swift.String]) -> [Swift.String] {
            [platform, configuration] + (defaults ? ["default-traits"] : [])
                + (untraited.isEmpty ? [] : ["without-traits:\(untraited.sorted().joined(separator: ","))"])
        }

        func subject(of name: Swift.String, for method: Fleet::Fleet.Sweep.Method?) -> Fleet::Fleet.Sweep.Subject? {
            Fleet::Fleet.Sweep.Subject(name, in: graph)?.subject(of: method, named: name, resting: reasons)
        }

        func measurement(
            of name: Swift.String,
            for method: Fleet::Fleet.Sweep.Method? = nil,
            check: Swift.String,
            roots: [Swift.String],
            checkouts: Swift.String
        ) -> Sweep::Sweep.Measurement? {
            guard let subject = subject(of: name, for: method) else { return nil }
            return subject.measurement(
                resolved: subject.outside.isEmpty ? [:] : Self.resolved(subject.outside, roots: roots, checkouts: checkouts),
                compiler: compiler,
                machine: machine,
                check: check
            )
        }

        static func resolved(_ named: [Swift.String], roots: [Swift.String], checkouts: Swift.String) -> [Swift.String: Swift.String] {
            let pins = roots.compactMap { root -> Fleet::Fleet.Compare.Pins? in
                guard let text = text(at: "\(root)/Package.resolved") else { return nil }
                do throws(Fleet::Fleet.Error) { return try .init(json: text) } catch { return nil }
            }
            var found: [Swift.String: Swift.String] = [:]
            var next = named
            while let repository = next.popLast() {
                guard found[repository] == nil, let slug = Fleet::Fleet.Repository.Slug(repository) else { continue }
                let pin = pins.lazy.compactMap { $0[slug] }.first
                found[repository] = pin.map { "\($0.revision)" } ?? "unresolved"
                guard let pin, let manifest = text(at: "\(checkouts)/\(pin.checkout)/Package.swift") else { continue }
                next += Sweep::Sweep.Manifests.repositories(namedIn: manifest).filter { name in
                    Fleet::Fleet.Repository.Slug(name).flatMap { slug in pins.first { $0[slug] != nil } } != nil
                }
            }
            return found
        }

        private static func text(at file: Swift.String) -> Swift.String? {
            do {
                let path = try Fleet.Application.Compose.path(file)
                guard File(path).stat.isFile else { return nil }
                return try Fleet::Fleet.Composition.text(at: path)
            } catch {
                return nil
            }
        }
    }
#endif
