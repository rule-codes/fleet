#if Command
    internal import Cardinal
    internal import Package
    package import Fleet
    package import Fleet_Laws
    package import Fleet_Standard
    internal import Markdown
    internal import Sweep
    package import Version

    extension Fleet {
        package enum Readme {}
    }

    extension Fleet.Readme {
        package static let listed: Swift.Set<Swift.String> = ["struct", "enum", "class", "actor", "protocol", "typealias", "macro"]

        package static func render(
            repository: Fleet.Repository.Slug,
            row: Fleet.Inventory.Row?,
            manifest: Manifest,
            interface: Interface?,
            counted: Swift.Set<Swift.String> = [],
            contracts: [Contract] = [],
            offer: Offer? = nil,
            laws: Fleet.Laws,
            clashes: [Clash] = [],
            carried: [Clash] = [],
            standard: Fleet.Standard? = nil,
            suites: [Suite] = [],
            existing: Swift.String? = nil,
            earlier: Swift.String? = nil,
            noticed: Swift.Bool = false,
            released version: Version.Semantic? = nil
        ) -> Swift.String {
            let name = repository.name
            var lines: [Swift.String] = ["# \(name)", ""]
            if let independence = independence(of: repository, row: row, manifest: manifest) { lines += [independence, ""] }
            if let description = row?.description, !description.isEmpty { lines += [description, ""] }
            if let kind = row?.kind, !kind.isEmpty { lines += ["Class: \(kind).", ""] }
            func section(_ section: Section, _ items: [Swift.String]) {
                guard !items.isEmpty else { return }
                lines += [section.rawValue, ""] + items.map { "- \($0)" } + [""]
            }
            if row?.visibility != "private" { lines += [licence(offer), ""] }
            if let coverage = coverage(of: row, suites: suites) { lines += [coverage, ""] }
            section(.install, install(repository: repository, package: name, manifest: manifest, released: version))
            var said: Swift.Set<Clash> = []
            for clash in clashes + carried where said.insert(clash).inserted {
                lines += beside(clash, repository: repository, package: name, manifest: manifest)
            }
            func keep(_ kept: Kept) {
                guard let text = kept.section(in: existing) ?? kept.section(in: earlier) else { return }
                lines += [text, ""]
            }
            keep(.start)
            section(.products, manifest.products.map { "\(code($0.name)) (\($0.kind))" })
            section(.traits, manifest.traits.map { code($0) })
            section(.platforms, manifest.platforms)
            if let interface {
                let modules = interface.modules.map { module in
                    (module.name, module.symbols.filter { listed.contains($0.kind) }.sorted { $0.name < $1.name })
                }
                .filter { !$0.1.isEmpty }
                if !modules.isEmpty {
                    lines += [Section.interface.rawValue, ""]
                    for (module, symbols) in modules {
                        let items =
                            counted.contains(module)
                            ? ["- \(code(Swift.String(symbols.count))) (generated \(symbols.count == 1 ? "declaration" : "declarations"))"]
                            : symbols.map { "- \(code($0.name)) (\($0.kind))" }
                        lines += ["### \(module)", ""] + items + [""]
                    }
                }
            }
            if !contracts.isEmpty {
                lines += [Section.operations.rawValue, ""]
                for contract in contracts {
                    lines += ["### \(code(contract.name))", ""]
                    for operation in contract.operations {
                        let route = [operation.method, operation.path?.text].compactMap(\.self).joined(separator: " ")
                        let written = [route.isEmpty ? nil : code(route), operation.isUnread ? "route not read" : nil].compactMap(\.self)
                        let stated = written.isEmpty ? "" : ": " + written.joined(separator: ", ")
                        lines.append("- \(code(operation.name))\(stated)")
                    }
                    lines.append("")
                }
            }
            section(.laws, laws.names.map(code))
            section(.later, (row?.later ?? []).map(answer))
            if let standard {
                let items = omissions(of: standard)
                if !items.isEmpty { lines += [Kept.leftOut.rawValue, ""] + items.map { "- \($0)" } + [""] }
            } else {
                keep(.leftOut)
            }
            if noticed {
                lines += [Kept.notice.rawValue, "", "The notices of third-party material are in [\(notices)](\(notices)).", ""]
            } else {
                keep(.notice)
            }
            return lines.trimmingSuffix(while: \.isEmpty).joined(separator: "\n") + "\n"
        }
    }

    extension Fleet.Readme {
        package static func code(_ text: Swift.String) -> Swift.String {
            let fence = "`" + Swift.String(repeating: "`", count: Int(clamping: Markdown.Writer.longest(of: "`", in: text)))
            let pad = text.hasPrefix("`") || text.hasSuffix("`") ? " " : ""
            return fence + pad + text + pad + fence
        }
    }

    extension Fleet.Readme {
        package static func findings(existing: Swift.String?, generated: Swift.String, earlier: Swift.String? = nil, stale: Swift.Bool = false) -> [Finding] {
            var findings: [Finding] = []
            if stale {
                findings.append(.interfaceStale)
            } else if existing != generated {
                findings.append(.differs)
                let handwritten = handwritten(in: existing)
                if !handwritten.isEmpty { findings.append(.handwritten(handwritten)) }
            }
            if let existing, let line = independence(in: generated), !states(affiliation: existing) {
                findings.append(.unstated(line))
            }
            for kept in Kept.allCases where kept.section(in: existing) == nil && kept.section(in: earlier) != nil {
                findings.append(.lost(kept))
            }
            return findings
        }

        package static func bullets(in text: Swift.String) -> [Swift.String] {
            var bullets: [Swift.String] = []
            var inside = false
            var fence = Fence()
            for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
                if fence.holds(line) { continue }
                if line.hasPrefix("## ") {
                    inside = line.trimmingSuffix(while: { $0 == " " }) == Section.laws.rawValue
                    continue
                }
                guard inside else { continue }
                if line.hasPrefix("- ") {
                    bullets.append(Swift.String(line.dropFirst(2)))
                } else if line.hasPrefix(" "), !line.allSatisfy({ $0 == " " }), let bullet = bullets.popLast() {
                    bullets.append(bullet + " " + line.drop { $0 == " " })
                }
            }
            return bullets
        }
    }

    extension Fleet.Readme {
        package static let commercial: Swift.String = "https://rule.codes/licence"

        package static func licence(_ offer: Offer?) -> Swift.String {
            let price = offer?.price.map { ", from \($0) a year" } ?? ""
            return "Licence: AGPL 3.0 only, or the [commercial licence](\(commercial))\(price)."
        }

        static let vendored: Swift.String = "An unofficial interface for the "

        package static func unofficial(_ vendor: Swift.String) -> Swift.String {
            "\(vendored)\(vendor) API. Not affiliated with or endorsed by \(vendor)."
        }

        package static func beside(_ clash: Clash, repository: Fleet.Repository.Slug, package: Swift.String, manifest: Manifest) -> [Swift.String] {
            guard !clash.shares(packageNameOf: repository) else {
                let alias = clash.module.map { " and give its \(code($0)) module an alias with `moduleAliases`" } ?? ""
                return [
                    "\(Clash.named), so an app that takes this package, directly or through "
                        + "another, and also wants \(clash.other) must take \(clash.other) as a copy or fork under another name\(alias).",
                    "",
                ]
            }
            guard let module = clash.module else { return [] }
            let opening = "\(Clash.shared)\(code(module)) here has the same name as the one of \(clash.other)"
            func line(_ product: Package::Package.Product.Name, _ package: Swift.String, _ new: Swift.String) -> [Swift.String] {
                let line = ".product(name: \"\(product.underlying)\", package: \"\(package)\", moduleAliases: [\"\(module)\": \"\(new)\"])"
                return ["\(opening); to use both, write:", "", code(line), ""]
            }
            switch clash.alias {
            case .theirs(let new): return line(clash.product ?? .init(_unchecked: module), clash.package, new)
            case .ours(let new): return line(.init(_unchecked: manifest.libraries.first ?? module), package, new)
            case .unknown: return ["\(opening), and no alias is known to build both into one app.", ""]
            }
        }

        package static func answer(_ later: Fleet.Inventory.Row.Later) -> Swift.String {
            "\(later.follows ? "Follows" : "Does not follow") \(later.document): \(later.reason)"
        }

        package static func install(
            repository: Fleet.Repository.Slug,
            package: Swift.String,
            manifest: Manifest,
            released version: Version.Semantic? = nil
        ) -> [Swift.String] {
            let libraries = manifest.libraries
            guard !libraries.isEmpty else { return [] }
            let requirement = version.map(Sweep::Sweep.Release.requirement) ?? "branch: \"main\""
            return [code(".package(url: \"https://github.com/\(repository)\", \(requirement))")]
                + libraries.map { library in
                    let product = code(".product(name: \"\(library)\", package: \"\(package)\")")
                    guard let trait = manifest.trait(of: library) else { return product }
                    let traits = manifest.enabled.isEmpty ? "" : ".defaults, "
                    return "\(product), which needs \(code("traits: [\(traits)\"\(trait)\"]")) on the `.package` line"
                }
        }
    }
#endif
