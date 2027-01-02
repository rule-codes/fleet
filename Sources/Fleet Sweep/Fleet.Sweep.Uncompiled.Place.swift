#if Command
    import Fleet
    package import Git

    extension Fleet.Sweep.Uncompiled {
        package struct Place: Swift.Sendable, Swift.Hashable {
            package let file: Git::Git.Path
            package let error: Swift.String
        }
    }

    extension Fleet.Sweep.Uncompiled.Place {
        init?(_ line: Swift.String, of checkout: Swift.String) {
            for mark in [": error: ", ": fatal error: "] {
                guard let end = line.firstRange(of: mark), let start = line[..<end.lowerBound].firstRange(of: "/\(checkout)/") else { continue }
                let parts = line[start.upperBound..<end.lowerBound].split(separator: ":", omittingEmptySubsequences: false)
                guard parts.count == 3, parts.dropFirst().allSatisfy({ !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }), let file = Git::Git.Path(rawValue: Swift.String(parts[0])) else {
                    return nil
                }
                self.init(file: file, error: Swift.String(line[parts[0].endIndex...].prefix(300)))
                return
            }
            return nil
        }
    }

    extension Fleet.Sweep.Uncompiled.Place: Swift.CustomStringConvertible {
        package var description: Swift.String { "\(file)\(error)" }
    }
#endif
