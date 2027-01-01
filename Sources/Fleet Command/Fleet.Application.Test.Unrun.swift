#if Command
    import Test
    import Test_Apple_Stream
    import File_System
    import Git
    import Git_Client
    import Package_Manager
    import Package_Manager_Model
    import Fleet
    import Fleet_Limits

    extension Fleet.Application.Test {
        struct Unrun {
            let absent: [Declared]
            let counted: [Declared]
            let skipped: [(test: Declared, comment: Swift.String)]
        }
    }

    extension Fleet.Application.Test.Unrun {
        init(
            of declared: [Fleet.Application.Test.Declared],
            contained: Swift.Set<Test::Test.Apple.Stream.Place>,
            skipped comments: [Test::Test.Apple.Stream.Place: Swift.String],
            holds: ((Swift.String) -> Swift.Bool)?
        ) {
            let missing = declared.filter { test in !contained.contains(test.place) }
            absent = missing.filter { test in !Self.isCounting(test.place.source) || holds?(test.place.source) ?? true }
            counted = missing.filter { test in Self.isCounting(test.place.source) && !(holds?(test.place.source) ?? true) }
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
                + counted.map { test in
                    "not run here: \(test.name) (\(test.place)): no target of the manifest holds its file; rule codes allocations --count judges it"
                }
                + skipped.map { test, comment in
                    "skipped: \(test.name) (\(test.place)): \(comment.isEmpty ? "its condition has no comment" : comment)"
                }
        }

        static func isCounting(_ file: Swift.String) -> Swift.Bool {
            file.hasPrefix("\(Fleet.Application.Lint.Counted.folder)/")
        }

        static func holding(at directory: Swift.String) throws(Fleet::Fleet.Error) -> (Swift.String) -> Swift.Bool {
            var targets: [(folder: Swift.String, target: Package.Manifest.Target)] = []
            for folder in ["", "Tests/"] {
                let package = File.Directory(try Fleet.Application.Compose.path("\(directory)/\(folder)"))
                guard File(try Fleet.Application.Compose.path("\(directory)/\(folder)Package.swift")).stat.isFile else { continue }
                do throws(Package.Manager.Error) {
                    targets += try Package.Manager().evaluation(at: package).targets.map { (folder, $0) }
                } catch {
                    throw .unmeasured("SwiftPM cannot read the manifest of \(directory)/\(folder): \(error)")
                }
            }
            return { file in targets.contains { folder, target in Self.holds(file, target: target, in: folder) } }
        }

        private static func holds(_ file: Swift.String, target: Package.Manifest.Target, in folder: Swift.String) -> Swift.Bool {
            guard let stated = target.path.map({ "\($0)" }) ?? (target.kind == .test ? "Tests/\(target.name)" : nil) else { return false }
            func parts(_ path: Swift.String) -> [Swift.Substring] { path.split(separator: "/").filter { $0 != "." } }
            let root = parts(folder) + parts(stated)
            let written = parts(file)
            guard written.starts(with: root) else { return false }
            let rest = written.dropFirst(root.count)
            func covers(_ path: Swift.String) -> Swift.Bool { rest.starts(with: parts(path)) }
            return !target.exclude.contains(where: covers) && (target.sources?.contains(where: covers) ?? true)
        }

        static func placed(_ place: Test::Test.Apple.Stream.Place, from directory: Swift.String) -> Test::Test.Apple.Stream.Place {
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
