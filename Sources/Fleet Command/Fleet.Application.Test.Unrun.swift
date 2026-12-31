#if Command
    import File_System
    import Git
    import Git_Client
    import Fleet
    import Fleet_Limits

    extension Fleet.Application.Test {
        struct Unrun {
            let absent: [Declared]
            let skipped: [(test: Declared, comment: Swift.String)]
        }
    }

    extension Fleet.Application.Test.Unrun {
        init(
            of declared: [Fleet.Application.Test.Declared],
            contained: Swift.Set<Fleet::Fleet.Limits.Place>,
            skipped comments: [Fleet::Fleet.Limits.Place: Swift.String]
        ) {
            absent = declared.filter { test in !contained.contains(test.place) }
            skipped = declared.compactMap { test in comments[test.place].map { comment in (test, comment) } }
        }

        static func judges(part: Swift.String, limits: Swift.Bool) -> Swift.Bool { part.isEmpty && !limits }

        func fails(forked: Swift.Bool) -> Swift.Bool { !forked && !absent.isEmpty }

        func lines(forked: Swift.Bool) -> [Swift.String] {
            let cause = "a trait that is off, an #if that is false, or a target or package of tests left out"
            return absent.map { test in
                "did not run: \(test.name) (\(test.place)): the run did not contain it (\(cause))"
                    + (forked ? "; in a fork it is only named" : "")
            }
                + skipped.map { test, comment in
                    "skipped: \(test.name) (\(test.place)): \(comment.isEmpty ? "its condition has no comment" : comment)"
                }
        }

        static func placed(_ place: Fleet::Fleet.Limits.Place, from directory: Swift.String) -> Fleet::Fleet.Limits.Place {
            guard directory != ".", !place.source.hasPrefix("/") else { return place }
            return .init(source: "\(directory)/\(place.source)", line: place.line)
        }

        static func isRead(_ file: Swift.String, isPackage: (Swift.String) -> Swift.Bool) -> Swift.Bool {
            let folders = file.split(separator: "/").dropLast()
            guard !folders.contains("Fixtures") else { return false }
            var path: [Swift.Substring] = []
            return !folders.contains { name in
                path.append(name)
                let folder = path.joined(separator: "/")
                return folder != "Tests" && isPackage(folder)
            }
        }

        static func declared(at directory: Swift.String, git: Git.Client = .init()) throws(Fleet::Fleet.Error) -> [Fleet.Application.Test.Declared] {
            let root = try Fleet.Application.Lint.root(at: directory)
            let changed = try Fleet.Application.Lint.Comparison(at: root, git: git).files
            func isPackage(_ folder: Swift.String) -> Swift.Bool {
                File.Path(checking: "\(root)/\(folder)/Package.swift").map { File($0).stat.isFile } == true
            }
            var declared: [Fleet.Application.Test.Declared] = []
            for file in changed.sorted() where Self.isRead(file, isPackage: isPackage) {
                let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(root)/\(file)"))
                guard text.contains("Test") else { continue }
                declared += Fleet.Application.Test.Declared.all(in: text, file: file)
            }
            return declared
        }
    }
#endif
