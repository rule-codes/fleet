#if Command
    internal import Fleet
    import Fleet_Composition

    extension Fleet.Sweep.XUnit {
        package static func skipping(in report: Swift.String, log: Swift.String) -> Swift.String {
            var skipped: Swift.Set<Swift.String> = []
            for line in Fleet.Composition.Log.plain(log).split(separator: "\n") where line.contains("Test Case '") {
                guard let test = Fleet.Sweep.Reason.test(Swift.String(line)), test.event == .skipped else { continue }
                skipped.insert(Fleet.Sweep.Unpassed.canonical(test.name, among: []))
            }
            guard !skipped.isEmpty else { return report }
            var classes: [Swift.String: Swift.Set<Swift.String>] = [:]
            for test in tests(in: [report]) { if let bare = bare(test) { classes[bare, default: []].insert(test) } }
            var written = ""
            var rest = report[...]
            while let start = rest.firstRange(of: "<testcase") {
                let tail = rest[start.lowerBound...]
                guard let end = tail.firstIndex(of: ">") else { break }
                let element = tail[..<end]
                let test = "\(plain(attribute("classname", in: element)))/\(plain(attribute("name", in: element)))"
                written += rest[..<start.lowerBound] + element + ">"
                let isAlone = bare(test).map { skipped.contains($0) && classes[$0]?.count == 1 } == true
                if skipped.contains(test) || isAlone, !element.hasSuffix("/") { written += "<skipped />" }
                rest = tail[tail.index(after: end)...]
            }
            return written + rest
        }

        private static func bare(_ test: Swift.String) -> Swift.String? {
            guard let slash = test.lastIndex(of: "/"), let dot = test[..<slash].lastIndex(of: ".") else { return nil }
            return Swift.String(test[test.index(after: dot)...])
        }
    }
#endif
