#if Command
    package import Fleet
    internal import ISO_4217

    extension Fleet.Readme {
        package static func renewed(_ readme: Swift.String, offer: Fleet.Readme.Offer) -> Swift.String {
            renewed(readme, licence: licence(offer))
        }

        package static func renewed(_ readme: Swift.String, from source: Swift.String) -> Swift.String? {
            let licence = licences(in: source).first.flatMap { line in
                licences(in: readme).isEmpty ? nil : renewed(readme, licence: line)
            }
            let affiliation = independence(in: source).flatMap { line in
                states(affiliation: readme) ? nil : line
            }
            guard let affiliation else { return licence }
            return placed(independence: affiliation, in: licence ?? readme)
        }

        private static func licences(in readme: Swift.String) -> [Swift.String] {
            var found: [Swift.String] = []
            _ = renewed(readme) { line in
                found.append(line)
                return line
            }
            return found
        }

        private static func renewed(_ readme: Swift.String, licence: Swift.String) -> Swift.String {
            renewed(readme) { _ in licence }
        }

        private static func renewed(_ readme: Swift.String, by renewal: (Swift.String) -> Swift.String) -> Swift.String {
            var fence = Fence()
            var opening = true
            return readme.split(separator: "\n", omittingEmptySubsequences: false).map { line in
                guard opening, !fence.holds(line) else { return Swift.String(line) }
                if line.hasPrefix("## ") { opening = false }
                return isLicence(line) ? renewal(Swift.String(line)) : Swift.String(line)
            }
            .joined(separator: "\n")
        }

        static func isLicence(_ line: Swift.Substring) -> Swift.Bool {
            guard line != licence(nil) else { return true }
            let rest = line.split(separator: "), from ", maxSplits: 1, omittingEmptySubsequences: false).dropFirst().joined()
            let price = rest.split(separator: " a year.", maxSplits: 1, omittingEmptySubsequences: false).prefix(1).joined()
            guard let yearly = Swift.Int(price.filter { $0.isASCII && $0.isNumber }) else { return false }
            let currency: ISO.`4217`.Code
            do throws(ISO.`4217`.Code.Error) {
                currency = try .init(price.hasPrefix("€") ? "EUR" : Swift.String(price.prefix(3)))
            } catch {
                return false
            }
            return line == licence(.init(currency: currency, yearly: [yearly]))
        }
    }
#endif
