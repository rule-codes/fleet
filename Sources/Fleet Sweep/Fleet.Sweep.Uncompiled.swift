#if Command
    package import Git
    package import JSON
    package import Fleet
    import Fleet_Composition

    extension Fleet.Sweep {
        package struct Uncompiled: Swift.Sendable, Swift.Equatable {
            package let tests: [Place]
            package let others: [Swift.String]
        }
    }

    extension Fleet.Sweep.Uncompiled {
        package init(log: Swift.String, of checkout: Swift.String, tests folders: some Swift.Sequence<Git::Git.Path>) {
            var tests: [Place] = []
            var others: [Swift.String] = []
            for reported in Fleet.Composition.Log.plain(log).split(separator: "\n") {
                let line = Self.slashed(reported)
                guard line.contains(": error: ") || line.contains(": fatal error: ") else { continue }
                if let place = Place(line, of: checkout), folders.contains(where: place.file.isWithin) {
                    if !tests.contains(place) { tests.append(place) }
                } else {
                    others.append(Fleet.Sweep.Reason.shortened(line))
                }
            }
            self.init(tests: tests, others: others)
        }

        private static func slashed(_ line: Swift.Substring) -> Swift.String {
            Swift.String(line.map { $0 == "\\" ? "/" : $0 })
        }

        package static func folders(of dump: JSON) -> [Swift.String: Git::Git.Path] {
            var folders: [Swift.String: Git::Git.Path] = [:]
            for target in dump["targets"].array ?? [] where Swift.String(target["type"]) == "test" {
                let name = Swift.String(target["name"])
                folders[name] = Git::Git.Path(rawValue: Swift.String(target["path"] as JSON?) ?? "Tests/\(name)")
            }
            return folders
        }

        package var files: [Git::Git.Path] {
            var files: [Git::Git.Path] = []
            for place in tests where !files.contains(place.file) { files.append(place.file) }
            return files
        }

        package var isInTestsAlone: Swift.Bool { !tests.isEmpty && others.isEmpty }

        package func ground(in original: Self) -> Swift.String? {
            guard isInTestsAlone, let first = tests.first else { return nil }
            let own = "its tests do not compile here, in files that are the original's byte for byte (\(files.map(\.description).joined(separator: ", "))): \(first)"
            if let other = original.others.first { return "\(own); the original does not build here: \(Swift.String(other.prefix(300)))" }
            guard tests.allSatisfy(original.tests.contains) else { return nil }
            return "\(own); the original's own tests fail here with the same errors"
        }
    }
#endif
