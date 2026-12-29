#if Command
    internal import Fleet

    extension Fleet.Composition.Log {
        package static func undeclared(in text: Swift.String) -> [(package: Swift.String, reason: Swift.String)] {
            var found: [(package: Swift.String, reason: Swift.String)] = []
            for line in plain(text).split(separator: "\n") {
                guard let start = line.firstRange(of: "error: ") else { continue }
                let reason = line[start.upperBound...]
                guard let parents = parents(in: reason) else { continue }
                for package in parents.split(separator: "'", omittingEmptySubsequences: false).enumerated() where !package.offset.isMultiple(of: 2) {
                    let name = package.element.lowercased()
                    if !found.contains(where: { $0.package == name }) { found.append((name, Swift.String(reason))) }
                }
            }
            return found
        }

        private static func parents(in reason: Swift.Substring) -> Swift.Substring? {
            let forms = [
                (start: "Trait '", by: "' enabled by ", end: " is not declared by package '"),
                (start: "Package '", by: "", end: " enables traits ["),
                (start: "Disabled default traits by ", by: "Disabled default traits by ", end: " on package '"),
            ]
            for form in forms where reason.hasPrefix(form.start) {
                guard let end = reason.firstRange(of: form.end) else { continue }
                let head = reason[..<end.lowerBound]
                var parents = head
                if !form.by.isEmpty {
                    guard let by = head.firstRange(of: form.by) else { continue }
                    parents = head[by.upperBound...]
                }
                guard ["Package '", "package '", "parent packages '"].contains(where: parents.hasPrefix) else { continue }
                return parents
            }
            return nil
        }
    }
#endif
