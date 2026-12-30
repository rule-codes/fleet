#if Command
    import File_System
    import Fleet

    extension Fleet.Application.Fork.Oracle {
        static func lay(fixtures package: Swift.String) throws(Fleet::Fleet.Error) {
            var files: [Swift.String: Swift.String] = [:]
            for entry in Fleet.Application.Fork.Surface.entries(of: "\(package)/Tests") {
                let path = try Fleet.Application.Compose.canonical(try Fleet.Application.Compose.path("\(package)/Tests/\(entry)"))
                let found =
                    File(path).stat.isFile
                    ? ["\(path)"].filter(Self.isFixture)
                    : try Fleet.Application.Allocations.files(under: "\(path)", where: Self.isFixture)
                for file in found {
                    let name = Fleet.Application.Allocations.basename(file)
                    if files[name] == nil { files[name] = file }
                }
            }
            guard !files.isEmpty else { return }
            let marker = ".xctest/Contents/MacOS/"
            let executables = try Fleet.Application.Allocations.files(under: "\(package)/.build") { $0.contains(marker) }
            let bundles = Swift.Set(executables.compactMap { file in file.firstRange(of: marker).map { "\(file[..<$0.lowerBound]).xctest" } })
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

        private static func isFixture(_ file: Swift.String) -> Swift.Bool {
            let name = Fleet.Application.Allocations.basename(file)
            let sources = [".swift", ".c", ".h", ".m", ".mm", ".cc", ".cpp", ".hpp", ".s", ".md", ".plist", ".modulemap"]
            return !name.hasPrefix(".") && !sources.contains { name.hasSuffix($0) }
        }
    }
#endif
