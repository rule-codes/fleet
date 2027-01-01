#if Command
    public import Git
    public import Fleet

    extension Fleet.Repository.Policy.Body {
        static let series: Swift.Set<Swift.String> = ["ietf-rfc", "nist-fips", "nist-sp", "nist-sp-800"]

        static let first = 5378

        static let unlicensed: Swift.Set<Swift.Int> = [7748, 8032, 8439, 9923]

        public func covers(_ slug: Fleet::Fleet.Repository.Slug) -> Swift.Bool {
            let repository = slug.name
            guard let prefix, repository.hasPrefix(prefix), !Self.series.contains(repository), !repository.hasSuffix("-publications") else { return false }
            guard self == Self.ietf else { return true }
            return Self.isLicensed(repository.dropFirst(prefix.count))
        }

        public func cited(in line: Swift.Substring) -> Swift.Bool {
            let comment = line.drop { $0 == " " || $0 == "\t" }
            guard comment.hasPrefix("//"), let mark = comment.firstRange(of: "SOURCE:") else { return false }
            let cited = comment[mark.upperBound...]
            guard self == Self.ietf else { return citations.contains { cited.contains($0) } }
            return cited.split(separator: "RFC").dropFirst().contains { Self.isLicensed($0.drop { $0 == " " || $0 == "-" }) }
        }

        public func named(by path: Git.Path) -> Swift.Bool {
            path.components.suffix(1).contains { file in files.contains { file.contains($0) } }
        }

        static func isLicensed(_ number: Swift.Substring) -> Swift.Bool {
            Swift.Int(number.prefix { $0.isWholeNumber }).map { $0 >= first && !unlicensed.contains($0) } ?? false
        }
    }
#endif
