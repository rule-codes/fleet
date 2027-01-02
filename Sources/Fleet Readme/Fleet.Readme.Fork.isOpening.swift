#if Command
    package import Fleet
    import Version

    extension Fleet.Readme.Fork {
        package func render(offer: Fleet.Readme.Offer?, existing: Swift.String?) -> Swift.String {
            var page = page(of: existing)
            if isFinished {
                page.state(differences)
                page.blocks = page.blocks.map(renewed)
            }
            var blocks = ["# \(repository.name)"] + opening(offer: offer)
            if isFinished {
                let introduction = page.blocks.prefix(1).filter { !$0.hasPrefix("## ") }
                blocks += introduction
                if let swap, !page.blocks.contains(where: isNamed) {
                    if let index = page.blocks.firstIndex(where: Self.isSwap) {
                        let held = Page.block(Swift.Array(page.blocks[index].split(separator: "\n", omittingEmptySubsequences: false).dropFirst()))
                        page.blocks[index] = held.isEmpty ? swap : "\(swap)\n\n\(held)"
                    } else {
                        blocks.append(swap)
                    }
                }
                blocks += page.blocks.dropFirst(introduction.count)
                blocks.append(licence(offer: offer))
            }
            guard let original = page.original else { return blocks.joined(separator: "\n\n") + "\n" }
            return (blocks + ["\(Page.original)\n\n\(original)"]).joined(separator: "\n\n")
        }

        package func findings(existing: Swift.String?, generated: Swift.String) -> [Fleet.Readme.Finding] {
            guard existing != generated else { return [] }
            let foreign = page(of: existing).foreign
            return [.differs] + (foreign.isEmpty ? [] : [.foreign(foreign)])
        }

        private func page(of existing: Swift.String?) -> Page {
            isFinished ? Page(finished: existing ?? "", of: self) : Page(unfinished: existing ?? "", of: self)
        }

        private func isNamed(in block: Swift.String) -> Swift.Bool {
            block.lowercased().contains(".package(url: \"https://github.com/\(repository)".lowercased())
        }
    }

    extension Fleet.Readme.Fork {
        private var owner: Swift.String { original.repository.owner }

        private var ours: Swift.String { Self.files(documents.filter(\.isOurs)) }

        private func opening(offer: Fleet.Readme.Offer?) -> [Swift.String] {
            let matched = version.map { " \($0)" } ?? ""
            let (subject, apart, place) =
                original.isTransferred
                ? ("\(original.repository.name)\(matched) by \(owner), maintained in \(Fleet.forks)", "", "")
                : (
                    "A fork of [\(original.repository)](https://github.com/\(original.repository))\(matched)", " Not affiliated with \(owner).",
                    ", and is available at the link above"
                )
            let work = "The original is the work of \(owner)" + (licences.isEmpty ? "" : ", under \(Self.named(licences))")
            guard isFinished else {
                let files = theirs.isEmpty ? "" : " (\(Self.files(theirs)))"
                let advice = original.isTransferred ? "" : " Take the original until this fork is finished."
                return ["\(subject), not finished: its code is still the original's.\(apart)", "\(work)\(files)\(place).\(advice)"]
            }
            let kept = notices.isEmpty ? "" : " Its code in this fork keeps that licence and its notice (\(Self.files(notices)))."
            let others = parts.map { " A part of it is under \(Self.named($0.licences)) (\(Self.files([$0])))." }.joined()
            return [
                "\(subject): its API over rule.codes' packages.\(apart)",
                "\(work)\(place).\(kept)\(others) rule.codes' own code is under the AGPL 3.0 only, so the package as a whole is under the AGPL 3.0 (\(ours)), "
                    + "or under \(Self.commercial(offer)).",
            ]
        }

        static func isOpening(_ line: Swift.Substring, of original: Fleet.Repository.Slug) -> Swift.Bool {
            let line = line.lowercased()
            let (stated, owner) = ("\(original)".lowercased(), original.owner.description.lowercased())
            return ["building this package gives a work under the agpl 3.0 (`license`)", "a fork of `\(stated)`", "a fork of [\(stated)](", "the original is the work of \(owner)"]
                .contains { line.hasPrefix($0) }
                || (line.hasPrefix("\(original.name.description.lowercased()) ") && line.contains(" by \(owner), maintained in \(Fleet.forks)"))
        }

        private static let items = (ours: "- rule.codes' own code: ", theirs: "- The original's code: ", part: "- A part of the original: ")

        static func isLicence(_ line: Swift.Substring) -> Swift.Bool {
            line.hasPrefix(items.ours) || line.hasPrefix(items.theirs) || line.hasPrefix(items.part)
        }

        private func licence(offer: Fleet.Readme.Offer?) -> Swift.String {
            let kept = notices.isEmpty ? [] : ["\(Self.items.theirs)\(licences.isEmpty ? "its own licence" : Self.named(licences)) (\(Self.files(notices)))."]
            let others = parts.map { "\(Self.items.part)\(Self.named($0.licences)) (\(Self.files([$0])))." }
            return ([Page.licence, "", "\(Self.items.ours)the AGPL 3.0 only (\(ours)), or \(Self.commercial(offer))."] + kept + others).joined(separator: "\n")
        }

        private static func commercial(_ offer: Fleet.Readme.Offer?) -> Swift.String {
            let link = "the [commercial licence](\(Fleet.Readme.commercial))"
            guard let offer else { return link }
            return offer.isSelling ? link + (offer.price.map { ", from \($0) a year" } ?? "") : "\(link), which is not on sale yet"
        }

        private static func named(_ licences: [Swift.String]) -> Swift.String {
            Fleet.Readme.joined(
                licences.map { licence in
                    switch licence {
                    case "Unlicense": "the Unlicense"
                    case "CC0": "CC0 1.0"
                    default: "the \(licence) licence"
                    }
                }
            )
        }

        private static func files(_ documents: [Document]) -> Swift.String { Fleet.Readme.joined(documents.map { Fleet.Readme.code($0.name) }) }
    }

    extension Fleet.Readme.Fork {
        private var release: Version.Semantic? {
            guard !original.isTransferred, let version, version.prerelease.isEmpty, version.build.isEmpty else { return nil }
            return version
        }

        private static func isSwap(_ block: Swift.String) -> Swift.Bool {
            block.split(separator: "\n", omittingEmptySubsequences: false).first?.trimmingSuffix(while: \.isWhitespace) == Page.swap[...]
        }

        private func renewed(_ block: Swift.String) -> Swift.String {
            guard Self.isSwap(block), let release else { return block }
            let theirs = "https://github.com/\(original.repository)"
            let stated = [theirs, "\(theirs).git"].map { ".package(url: \"\($0)\", from: \"" }
            return block.split(separator: "\n", omittingEmptySubsequences: false)
                .map { line in
                    guard let start = stated.first(where: { line.hasPrefix($0) }) else { return Swift.String(line) }
                    let rest = line.dropFirst(start.count)
                    guard let end = rest.firstIndex(of: "\"") else { return Swift.String(line) }
                    return "\(start)\(release)\(rest[end...])"
                }
                .joined(separator: "\n")
        }

        private var swap: Swift.String? {
            guard let product, let from = release else { return nil }
            let (theirs, ours) = ("https://github.com/\(original.repository)", "https://github.com/\(repository)")
            let name =
                original.repository.name.lowercased() == repository.name.lowercased()
                ? "The `package:` names stay." : "The `package:` name changes in every product the manifest takes from it."
            return """
                \(Page.swap)

                ```swift
                // The original
                .package(url: "\(theirs)", from: "\(from)")
                .product(name: "\(product)", package: "\(original.repository.name)")

                // This fork
                .package(url: "\(ours)", branch: "main")
                .product(name: "\(product)", package: "\(repository.name)")
                ```

                \(name) Where another dependency still takes the original, the root package also sets a mirror, for the address as that dependency writes it. Then update, because a `Package.resolved` from before keeps the original's commit; the last line names the commit that was built:

                ```sh
                swift package config set-mirror --original \(theirs) --mirror \(ours)
                swift package config set-mirror --original \(theirs).git --mirror \(ours)
                swift package update
                git -C .build/checkouts/\(repository.name) rev-parse HEAD
                ```
                """
        }
    }
#endif
