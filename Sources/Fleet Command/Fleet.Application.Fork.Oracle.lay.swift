#if Command
    import File_System
    import Fleet

    extension Fleet.Application.Fork.Oracle {
        static func lay(fixtures package: Swift.String) throws(Fleet::Fleet.Error) {
            var files: [Swift.String: Swift.String] = [:]
            for file in try Self.fixtures(of: "\(package)/Tests") {
                let name = Fleet.Application.Allocations.basename("\(file)")
                if files[name] == nil { files[name] = "\(try Fleet.Application.Compose.canonical(file))" }
            }
            guard !files.isEmpty else { return }
            let marker = ".xctest/Contents/MacOS/"
            let executables = try Fleet.Application.Allocations.files(under: "\(package)/.build") { $0.contains(marker) }
            let bundles = Swift.Set(executables.compactMap { file in file.split(separator: marker, maxSplits: 1, omittingEmptySubsequences: false).first.map { "\($0).xctest" } })
            for bundle in bundles.sorted() {
                let resources = "\(bundle)/Contents/Resources"
                try Fleet.Application.Allocations.create(resources)
                for (name, file) in files.sorted(by: { $0.key < $1.key }) {
                    let target = try Fleet.Application.Compose.path("\(resources)/\(name)")
                    guard !File.System.Stat.exists(at: target) else { continue }
                    let source = try Fleet.Application.Compose.path(file)
                    do throws(File.System.Copy.Error) {
                        try File.System.Copy.copy(from: source, to: target)
                    } catch {
                        throw .filesystem("cannot copy \(file) to \(target): \(error)")
                    }
                }
            }
        }

        private static func fixtures(of tests: Swift.String) throws(Fleet::Fleet.Error) -> [File.Path] {
            let root = try Fleet.Application.Compose.path(tests)
            guard File.System.Stat.exists(at: root) else { return [] }
            do throws(File.Directory.Walk.Error) {
                return try File.Directory(root).walk(options: .init(followSymlinks: true))
                    .compactMap(\.validPath)
                    .filter { Self.isFixture("\($0)") && File.System.Stat.isFile(at: $0) }
                    .sorted { "\($0)" < "\($1)" }
            } catch {
                throw .filesystem("cannot list \(root): \(error)")
            }
        }

        private static func isFixture(_ file: Swift.String) -> Swift.Bool {
            let name = Fleet.Application.Allocations.basename(file)
            let sources = [".swift", ".c", ".h", ".m", ".mm", ".cc", ".cpp", ".hpp", ".s", ".md", ".plist", ".modulemap"]
            return !name.hasPrefix(".") && !sources.contains { name.hasSuffix($0) }
        }
    }
#endif
