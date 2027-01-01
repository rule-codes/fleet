#if Command
    internal import Source
    internal import Source_Swift
    internal import Source_Swift_Conformance
    import JSON
    import Fleet

    extension Fleet.Application.Conformances {
        struct Settling {
            let copy: Swift.String
            let probe: Swift.String
            let scratch: Swift.String
            let products: [Swift.String]
            let traits: [Swift.String]
            let others: [Swift.String]
        }
    }

    extension Fleet.Application.Conformances.Settling {
        init(
            copy: Swift.String,
            probe: Swift.String,
            scratch: Swift.String,
            versions: Swift.String,
            products: [Swift.String]
        ) async throws(Fleet::Fleet.Error) {
            let dump = try await Fleet.Application.Conformances.dump(of: copy)
            self.copy = copy
            self.probe = probe
            self.scratch = scratch
            self.products = products
            self.traits = try Fleet.Application.Conformances.traits(dumped: dump)
            self.others = try Self.others(dumped: dump)
            for everyTrait in traits.isEmpty ? [true] : [true, false] {
                let package = place(everyTrait: everyTrait).package
                let directory = "\(package)/Sources/ConformanceProbe"
                try Fleet.Application.Allocations.create(directory)
                try Fleet.Application.Rename.write("", to: Fleet.Application.Compose.path("\(directory)/Probe.swift"))
                let mirrors = Fleet.Application.Sweep.Pinned.file
                try Fleet.Application.Allocations.mirror(from: "\(copy)/\(mirrors)", to: "\(package)/\(mirrors)")
                try Fleet.Application.Allocations.mirror(from: versions, to: "\(package)/\(Fleet.Application.Sweep.Pinned.resolved)")
            }
        }

        // One build folder holds one set of traits: a build with another set compiles the dependencies again.
        func place(everyTrait: Swift.Bool) -> (package: Swift.String, scratch: Swift.String) {
            everyTrait ? (probe, scratch) : ("\(probe)-default", "\(probe)-default/.build")
        }

        static func others(dumped text: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String] {
            do throws(JSON.Error) {
                let manifest = try JSON.parse(text)
                var dependencies: [Swift.String: [Swift.String]] = [:]
                var buildable: [Swift.String] = []
                for target in manifest["targets"].array ?? [] {
                    guard let name = Swift.String(target["name"] as JSON?) else { continue }
                    if ["regular", "executable", "macro"].contains(Swift.String(target["type"] as JSON?) ?? "") { buildable.append(name) }
                    dependencies[name] = (target["dependencies"].array ?? []).compactMap { dependency in
                        ["byName", "target"].lazy.compactMap { kind -> Swift.String? in
                            guard let written = dependency[kind].array, written.count == 2, written[1].isNull else { return nil }
                            return Swift.String(written[0] as JSON?)
                        }.first
                    }
                }
                var held: Swift.Set<Swift.String> = []
                var next = (manifest["products"].array ?? []).filter { $0["type"]["library"].array != nil }
                    .flatMap { ($0["targets"].array ?? []).compactMap { Swift.String($0 as JSON?) } }
                while let name = next.popLast() {
                    if held.insert(name).inserted { next += dependencies[name] ?? [] }
                }
                return buildable.filter { !held.contains($0) }.sorted()
            } catch {
                throw .configuration("the evaluated manifest is not JSON: \(error)")
            }
        }

        func declared(_ names: Swift.Set<Swift.String>) async throws(Fleet::Fleet.Error) -> Swift.Set<Swift.String> {
            guard !names.isEmpty else { return [] }
            let file = try Fleet.Application.Compose.path("\(probe)/Sources/ConformanceProbe/Probe.swift")
            let asked = Source::Source.Swift.Conformance.Foreign(asking: names)
            try Fleet.Application.Rename.write(asked.text, to: file)
            let build = try await built(everyTrait: true)
            try Fleet.Application.Rename.write("", to: file)
            let diagnostics = Source::Source.Swift.Conformance.Diagnostic.all(in: build.out + "\n" + build.err)
            guard let found = asked.declared(in: diagnostics) else {
                let why = Fleet.Application.Conformances.said(build.err + "\n" + build.out)
                throw .process("the probe that asks which stored types are of the C library does not build: \(why)")
            }
            return found
        }

        func built(everyTrait: Swift.Bool) async throws(Fleet::Fleet.Error) -> (code: Swift.Int, out: Swift.String, err: Swift.String, signal: Swift.Int?) {
            let place = place(everyTrait: everyTrait)
            try Fleet.Application.Rename.write(
                Fleet.Application.Conformances.manifest(dependency: copy, products: products, traits: everyTrait ? traits : []),
                to: Fleet.Application.Compose.path("\(place.package)/Package.swift")
            )
            let every = everyTrait ? ["--enable-all-traits"] : []
            var result = try await Fleet.Application.Sweep.Lint.run(["swift", "build", "--package-path", place.package, "--scratch-path", place.scratch] + every)
            for target in others where result.code == 0 {
                let next = try await Fleet.Application.Sweep.Lint.run(["swift", "build", "--package-path", copy, "--scratch-path", place.scratch, "--target", target] + every)
                result = (next.code, result.out + "\n" + next.out, result.err + "\n" + next.err, next.signal)
            }
            return result
        }
    }
#endif
