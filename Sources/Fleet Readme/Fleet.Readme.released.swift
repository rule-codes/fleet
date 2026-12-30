#if Command
    package import Fleet
    package import Version

    extension Fleet.Readme {
        package static func released(
            _ text: Swift.String,
            as version: Version.Semantic,
            repository: Fleet.Repository.Slug,
            manifest: Manifest
        ) throws(Fleet.Error) -> Swift.String {
            let wanted = install(repository: repository, package: repository.name, manifest: manifest, released: version).map { "- \($0)" }
            guard !wanted.isEmpty else { return text }
            let main = install(repository: repository, package: repository.name, manifest: manifest).map { "- \($0)" }
            let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(Swift.String.init)
            var fence = Fence()
            let heading = lines.firstIndex { !fence.holds($0[...]) && $0 == Section.install.rawValue }
            guard let heading else { throw .configuration("the README of \(repository) has no section \(Section.install.rawValue)") }
            let section = lines[heading...].dropFirst()
            let written = section.dropFirst().prefix(main.count)
            let rest = section.dropFirst().dropFirst(main.count)
            let earlier = (written.first?.split(separator: "\"") ?? []).compactMap { Version.Semantic(parsing: Swift.String($0)) }
            let forms =
                [main, wanted]
                + earlier.map { version in install(repository: repository, package: repository.name, manifest: manifest, released: version).map { "- \($0)" } }
            guard section.first?.isEmpty == true, rest.first?.hasPrefix("- ") != true, forms.contains(where: written.elementsEqual) else {
                throw .configuration("the install lines of the README of \(repository) are not those `rule codes readme` writes")
            }
            return (lines[...heading] + [""] + wanted + rest).joined(separator: "\n")
        }
    }
#endif
