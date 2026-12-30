#if Command
    internal import Fleet

    extension Fleet.Sweep {
        package enum Harness {}
    }

    extension Fleet.Sweep.Harness {
        package static func uses(in text: Swift.String, fleet: Swift.String) -> [Swift.String] {
            let signs = ["is deprecated", "has been renamed", "has been replaced"]
            var found: Swift.Set<Swift.String> = []
            for line in text.split(separator: "\n", omittingEmptySubsequences: true) where signs.contains(where: { line.contains($0) }) {
                found.insert(end(of: line, after: "/fleet/").map { "\(fleet)/" + $0 } ?? Swift.String(line))
            }
            return found.sorted()
        }

        package static func imports(unusedIn text: Swift.String, of name: Swift.String) -> [(file: Swift.String, line: Swift.Int)]? {
            let marker = "/fleet/\(name)/"
            var errors: [Swift.String: (file: Swift.String, line: Swift.Int)] = [:]
            for line in text.split(separator: "\n") {
                guard let start = line.firstRange(of: marker) else { continue }
                let error = line[start.upperBound...]
                guard let end = error.firstRange(of: ": error: ") else { continue }
                let place = error[..<end.lowerBound].split(separator: ":", omittingEmptySubsequences: false)
                guard place.count == 3, place[0].hasSuffix(".swift"), let line = Swift.Int(place[1]), Swift.Int(place[2]) != nil else { continue }
                errors[Swift.String(error)] = ("\(name)/\(place[0])", line)
            }
            guard !errors.isEmpty, errors.keys.allSatisfy({ $0.contains("UnusedImportAccess") }) else { return nil }
            return errors.sorted { $0.key < $1.key }.map(\.value)
        }

        package static func lowered(_ source: Swift.String, line: Swift.Int) -> Swift.String {
            guard line >= 1 else { return source }
            let lines = source.split(separator: "\n", omittingEmptySubsequences: false).enumerated().map { offset, text -> Swift.String in
                let words = text.drop { $0 == " " || $0 == "\t" }
                guard offset == line - 1, words.hasPrefix("public import ") else { return Swift.String(text) }
                return Swift.String(text.prefix { $0 == " " || $0 == "\t" }) + Swift.String(words.dropFirst("public ".count))
            }
            return lines.joined(separator: "\n")
        }

        package static func interface(exitedCleanly: Swift.Bool, output: Swift.String) -> Swift.String {
            if exitedCleanly { return "same" }
            let lines = output.split(separator: "\n")
            if output.contains("breaking change") {
                let breakage = lines.first { $0.contains("API breakage:") }.map { line in
                    end(of: line, after: "API breakage: ") ?? line
                }
                return "changed: \((breakage ?? "").prefix(200))"
            }
            return "not compared: \((lines.first { $0.contains("error:") } ?? "").prefix(200))"
        }

        private static func end(of line: Swift.Substring, after mark: Swift.String) -> Swift.Substring? {
            guard let first = line.firstRange(of: mark) else { return nil }
            var end = line[first.upperBound...]
            while let next = end.firstRange(of: mark) { end = end[next.upperBound...] }
            return end
        }
    }
#endif
