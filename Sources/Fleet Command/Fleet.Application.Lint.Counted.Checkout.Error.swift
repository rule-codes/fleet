#if Command
    import Fleet

    extension Fleet.Application.Lint.Counted.Checkout {
        struct Error: Sendable, Hashable {
            let file: Swift.String
            let place: Swift.String
            let message: Swift.String
        }
    }

    extension Fleet.Application.Lint.Counted.Checkout.Error {
        init?(_ line: Swift.Substring, folder: Swift.String) {
            guard let mark = line.firstRange(of: ": error: ") else { return nil }
            var head = line[..<mark.lowerBound]
            if head.hasPrefix(folder + "/") { head = head.dropFirst(folder.count + 1) }
            let parts = head.split(separator: ":")
            guard let file = parts.first, file.hasSuffix(".swift") else { return nil }
            self.init(
                file: Swift.String(file),
                place: parts.dropFirst().joined(separator: ":"),
                message: Swift.String(line[mark.upperBound...])
            )
        }

        var identity: Swift.String { "\(file): \(message)" }

        var note: Swift.String {
            "\(file):\(place): note: [hand count] it did not compile at origin/main either: \(message)"
        }

        var failure: Swift.String {
            "\(file):\(place): error: [hand count] this change breaks a hand-written allocation count: \(message)"
        }
    }
#endif
