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
            var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map(Swift.String.init)
            var fence = Fence()
            let heading = lines.firstIndex { !fence.holds($0[...]) && $0 == Section.install.rawValue }
            guard let heading else { throw .configuration("the README of \(repository) has no section \(Section.install.rawValue)") }
            let start = heading + 2
            let end = start + main.count
            guard end <= lines.endIndex, lines[heading + 1].isEmpty, end == lines.endIndex || !lines[end].hasPrefix("- ") else {
                throw .configuration("the install lines of the README of \(repository) are not those `rule codes readme` writes")
            }
            let written = Swift.Array(lines[start..<end])
            if written == wanted { return text }
            guard written == main else {
                throw .configuration("the install lines of the README of \(repository) are not those `rule codes readme` writes")
            }
            lines.replaceSubrange(start..<end, with: wanted)
            return lines.joined(separator: "\n")
        }
    }
#endif
