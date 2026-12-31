#if Command
    package import Fleet
    internal import ISO_4217

    extension Fleet.Readme {
        package static func renewed(_ readme: Swift.String, offer: Fleet.Readme.Offer) -> Swift.String {
            var fence = Fence()
            var opening = true
            return readme.split(separator: "\n", omittingEmptySubsequences: false).map { line in
                guard opening, !fence.holds(line) else { return Swift.String(line) }
                if line.hasPrefix("## ") { opening = false }
                return isLicence(line) ? licence(offer) : Swift.String(line)
            }
            .joined(separator: "\n")
        }

        static func isLicence(_ line: Swift.Substring) -> Swift.Bool {
            guard line != licence(nil) else { return true }
            guard let from = line.firstRange(of: "), from ")?.upperBound else { return false }
            let rest = line[from...]
            guard let end = rest.firstRange(of: " a year.")?.lowerBound else { return false }
            let price = rest[..<end]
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
