#if Command
    internal import Source
    internal import Source_Swift
    import File_System
    import Fleet
    import Fleet_Counted
    import Benchmark
    import Benchmark_Suite
    import Git

    extension Fleet.Application.Allocations {
        static func tested(
            _ library: Fleet::Fleet.Counted.Manifest.Library,
            hands: Swift.String,
            folder: Swift.String,
            limit: Swift.UInt16
        ) throws(Fleet::Fleet.Error) -> Counting? {
            let written = try Self.swiftFiles(under: hands)
            guard !written.isEmpty else { return nil }
            var texts: [Swift.String] = []
            for file in written { texts.append(try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))) }
            let records = Benchmark.Suite.Records(in: texts)
            var beside: [Swift.String] = []
            for file in try Self.swiftFiles(under: folder) {
                let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))
                guard !Source::Source.Swift.written(in: text).contains(where: { ["Testing", "XCTest"].contains($0) }) else { continue }
                beside.append(file)
                texts.append(text)
            }
            var counting = Counting(library: library, declarations: [], types: .init(), written: written, recorded: records.names)
            counting.unread = records.unread
            counting.modules = Swift.Set(texts.flatMap(Source::Source.Swift.written(in:)))
            counting.beside = beside
            counting.limit = limit
            return counting
        }

        static func beside(_ counting: Counting, into directory: Swift.String, from source: Source) throws(Fleet::Fleet.Error) -> [Swift.String] {
            guard !counting.beside.isEmpty else { return [] }
            let folder = "\(source.folder)/\(counting.library.path.description)"
            let prefix = "\(try Fleet.Application.Compose.path(folder))/"
            var placed: [Swift.String] = []
            for file in counting.beside {
                let relative = file.hasPrefix(prefix) ? Swift.String(file.dropFirst(prefix.count)) : Self.basename(file)
                let place = "\(directory)/\(Benchmark.Suite.Package.own(relative))"
                try Self.create(place.split(separator: "/", omittingEmptySubsequences: false).dropLast().joined(separator: "/"))
                let path = try Fleet.Application.Compose.path(file)
                let whole: File.Path
                do throws(File.System.Canonical.Error) {
                    whole = try File.System.Canonical.resolve(path)
                } catch {
                    throw .filesystem("cannot resolve \(file): \(error)")
                }
                try Self.put(Benchmark.Suite.Package.own(try Fleet.Application.Rename.text(at: path), from: "\(whole)"), at: place)
                placed.append(place)
            }
            return placed
        }
    }
#endif
