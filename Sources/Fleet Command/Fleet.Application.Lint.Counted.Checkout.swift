#if Command
    internal import Source
    internal import Source_Swift
    import File_System
    import Git
    import Git_Client
    import JSON
    import Package
    import Fleet
    import Fleet_Counted
    import Benchmark
    import Benchmark_Suite
    import Time

    extension Fleet.Application.Lint.Counted {
        struct Checkout: Sendable {
            let root: Swift.String
        }
    }

    extension Fleet.Application.Lint.Counted.Checkout {
        var scratch: Swift.String { "\(root)/.build/hand-counts" }

        func targets(changed: [Swift.String]) throws(Fleet::Fleet.Error) -> [Target] {
            try targets().filter { target in
                let own = "\(Fleet.Application.Lint.Counted.folder)/\(target.name)/"
                return changed.contains { file in
                    file.hasPrefix(own) || target.uses.contains { file.hasPrefix($0.folder + "/") }
                }
            }
        }

        private func manifest() throws(Fleet::Fleet.Error) -> Fleet::Fleet.Counted.Manifest {
            Fleet::Fleet.Counted.Manifest(
                try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path("\(root)/Package.swift"))
            )
        }

        func declaresTraits() throws(Fleet::Fleet.Error) -> Swift.Bool {
            try !manifest().traits.isEmpty
        }

        private func targets() throws(Fleet::Fleet.Error) -> [Target] {
            let manifest = try manifest()
            let libraries = manifest.libraries
            let own =
                libraries.map { (target: $0.target, folder: $0.path.description) }
                + manifest.supporting.map { (target: $0.target, folder: $0.path.description) }
            let modules = own.map { entry in
                (target: entry.target, module: Package::Package.Module(of: entry.target).name, folder: entry.folder)
            }
            var targets: [Target] = []
            for library in libraries {
                let folder = "\(root)/\(Fleet.Application.Lint.Counted.folder)/\(library.target)"
                let files = try Fleet.Application.Allocations.swiftFiles(under: folder)
                guard !files.isEmpty else { continue }
                var imported: Swift.Set<Swift.String> = []
                for file in files {
                    let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(file))
                    imported.formUnion(Source::Source.Swift.written(in: text))
                }
                targets.append(
                    Target(
                        name: library.target,
                        settings: library.settings,
                        files: files,
                        uses: modules.filter { $0.target == library.target || imported.contains($0.module) }
                    )
                )
            }
            return targets
        }

        func built() async throws(Fleet::Fleet.Error) -> Swift.String {
            let shown = try await Fleet.Application.Sweep.Lint.run(["swift", "build", "--package-path", root, "--show-bin-path"])
            guard shown.code == 0, let path = shown.out.split(separator: "\n").last else {
                throw .process("swift build --show-bin-path ended with \(shown.code): \(shown.err.prefix(400))")
            }
            return Swift.String(path)
        }

        func stale(_ target: Target, in built: Swift.String, deleted: [Swift.String]) throws(Fleet::Fleet.Error) -> [Swift.String] {
            var stale: [Swift.String] = []
            for use in target.uses {
                let made = [
                    "\(built)/\(use.module).swiftmodule", "\(built)/Modules/\(use.module).swiftmodule", "\(built)/\(use.target).o",
                ].compactMap(Self.changed).max()
                let gone = deleted.filter { $0.hasPrefix(use.folder + "/") }.map { file in
                    "\(root)/" + file.split(separator: "/").dropLast().joined(separator: "/")
                }
                let sources = try Fleet.Application.Allocations.swiftFiles(under: "\(root)/\(use.folder)")
                let last = (sources + gone).compactMap(Self.changed).max()
                if let made, last.map({ $0 <= made }) ?? true { continue }
                stale.append(use.target)
            }
            return stale
        }

        private static func changed(_ path: Swift.String) -> Time.Instant? {
            do {
                return try File.System.Stat.info(at: Fleet.Application.Compose.path(path), links: .followed).times.modification
            } catch {
                return nil
            }
        }

        func errors(of target: Target, in built: Swift.String) async throws(Fleet::Fleet.Error) -> [Error] {
            let stand = "\(scratch)/stand"
            try Fleet.Application.Compose.make(stand)
            let (suite, benchmark) = ("\(stand)/Allocations.swift", "\(stand)/Benchmark.swift")
            try Fleet.Application.Compose.write(Benchmark.Suite.Outline.text, at: suite)
            var searched = ["-I", built, "-I", "\(built)/Modules"]
            let held = try [built, "\(built)/Modules"].map { folder throws(Fleet::Fleet.Error) in
                File.System.Stat.exists(at: try Fleet.Application.Compose.path("\(folder)/Benchmark.swiftmodule"))
            }
            if !held.contains(true) {
                try Fleet.Application.Compose.write(Benchmark.Suite.Outline.benchmark, at: benchmark)
                let made = try await Fleet.Application.Sweep.Lint.run([
                    "swiftc", "-emit-module", "-parse-as-library", "-module-name", "Benchmark", "-o", "\(stand)/Benchmark.swiftmodule", benchmark,
                ])
                guard made.code == 0 else { throw .process("the module Benchmark was not made: \(made.err.prefix(400))") }
                searched += ["-I", stand]
            }
            for folder in try headers() { searched += ["-I", folder] }
            for map in try maps(in: built) { searched += ["-Xcc", "-fmodule-map-file=\(map)"] }
            searched += try await Self.testing()
            var command: [Swift.String] = ["swiftc", "-typecheck", "-parse-as-library", "-swift-version", "6", "-suppress-warnings"]
            command += ["-diagnostic-style", "llvm", "-module-name", "\(Package::Package.Module(of: target.name).name)_Allocations"]
            command += Benchmark.Suite.Outline.arguments(of: target.settings)
            command += searched
            command.append(suite)
            command += target.files
            let ended = try await Fleet.Application.Sweep.Lint.run(command)
            guard ended.code != 0 else { return [] }
            var seen: Swift.Set<Error> = []
            let errors = ended.err.split(separator: "\n").compactMap { Error($0, folder: root) }.filter { seen.insert($0).inserted }
            guard !errors.isEmpty else { throw .process("swiftc -typecheck ended with \(ended.code): \(ended.err.prefix(400))") }
            return errors
        }

        private func headers() throws(Fleet::Fleet.Error) -> [Swift.String] {
            var headers: [Swift.String] = []
            for package in [root] + (try Self.folders(in: "\(root)/.build/checkouts")) {
                for target in try Self.folders(in: "\(package)/Sources") {
                    let folder = "\(target)/include"
                    if File(try Fleet.Application.Compose.path("\(folder)/module.modulemap")).stat.isFile { headers.append(folder) }
                }
            }
            return headers
        }

        private func maps(in built: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String] {
            let intermediates = built.split(separator: "/").dropLast(2).joined(separator: "/")
            var maps: [Swift.String] = []
            for folder in try Self.folders(in: "/\(intermediates)/Intermediates.noindex") {
                guard folder.split(separator: "/").last?.hasPrefix("GeneratedModuleMaps") == true else { continue }
                for map in try Fleet.Application.Allocations.files(under: folder, where: { $0.hasSuffix(".modulemap") }) {
                    let text = try Fleet.Application.Rename.text(at: Fleet.Application.Compose.path(map))
                    if text.contains("umbrella ") { maps.append(map) }
                }
            }
            return maps
        }

        private static func folders(in folder: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String] {
            let path = try Fleet.Application.Compose.path(folder)
            guard File(path).stat.isDirectory else { return [] }
            return try Fleet::Fleet.Error.naming("cannot list \(folder)") { () throws(File.Directory.Contents.Error) in
                try File.Directory(path).directories().map { "\($0.path)" }.sorted()
            }
        }

        private static func testing() async throws(Fleet::Fleet.Error) -> [Swift.String] {
            #if os(macOS)
                let shown = try await Fleet.Application.Sweep.Lint.run(["swiftc", "-print-target-info"])
                let information: JSON
                do throws(JSON.Error) {
                    information = try JSON.parse(shown.out)
                } catch {
                    throw .process("swiftc -print-target-info gave no JSON: \(error)")
                }
                guard let resources = Swift.String(information["paths"]["runtimeResourcePath"] as JSON?) else {
                    throw .process("swiftc -print-target-info names no resource folder")
                }
                let macros = ["-plugin-path", "\(resources)/host/plugins/testing"]
                let library = "\(resources)/macosx/testing"
                if File(try Fleet.Application.Compose.path("\(library)/Testing.swiftmodule")).stat.isDirectory {
                    return ["-I", library] + macros
                }
                let platform = try await Fleet.Application.Sweep.Lint.run(["xcrun", "--sdk", "macosx", "--show-sdk-platform-path"])
                let folder = platform.out.split(separator: "\n").first.map(Swift.String.init) ?? ""
                return ["-F", "\(folder)/Developer/Library/Frameworks"] + macros
            #else
                return []
            #endif
        }

        func base(at commit: Git.Object.ID, git: Git.Client) throws(Fleet::Fleet.Error) -> Self {
            let folder = "\(scratch)/base"
            let path = try Fleet.Application.Compose.path(folder)
            let what = "cannot check out \("\(commit)".prefix(12))"
            try Fleet::Fleet.Error.naming(what, as: Fleet::Fleet.Error.repository) { () throws(Git.Client.Error) in
                let held = File(path).stat.isDirectory ? try git.contains(commit: commit, at: path) : false
                if !held {
                    Fleet.Application.Sweep.remove(folder)
                    try git.clone(root, checkout: .skipped, to: path)
                }
                try git.checkout(detached: commit, at: path)
            }
            let pins = "\(folder)/Package.resolved"
            if !File.System.Stat.exists(at: try Fleet.Application.Compose.path(pins)) {
                try Fleet.Application.Allocations.mirror(from: "\(root)/Package.resolved", to: pins)
            }
            return Self(root: folder)
        }

        func compiled(_ target: Target) async throws(Fleet::Fleet.Error) -> [Error] {
            guard let before = try targets().first(where: { $0.name == target.name }) else { return [] }
            for use in before.uses {
                let build = try await Fleet.Application.Sweep.Lint.run(["swift", "build", "--package-path", root, "--target", use.target, "--enable-all-traits"])
                guard build.code == 0 else { throw .process("\(use.target) does not build there: \((build.err + build.out).suffix(400))") }
            }
            return try await errors(of: before, in: try await built())
        }
    }
#endif
