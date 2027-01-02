#if Command
    import NIST_FIPS_180
    import JSON
    import Fleet
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep.Listing {
        static let checks = ["results", "allocations", "validate", "hops", "hidden", "secrets", "traps", "waivers", "break", "readme", "interface", "coverage", "conformances", "laws", "standard"]

        func hold() throws(Fleet::Fleet.Error) {
            for file in try Fleet.Application.Sweep.Graph.entries(of: work).sorted()
            where file.hasSuffix(".jsonl") && Self.checks.contains(where: { file.hasPrefix("\($0)-") }) {
                var lines = ""
                for line in try Fleet.Application.Sweep.lines("\(work)/\(file)") {
                    let held = list.held(line)
                    if held != line { print("\(Swift.String(line["name"])): \(Swift.String(held["detail"]))") }
                    lines += held.serialize() + "\n"
                }
                try Fleet.Application.Compose.write(lines, at: "\(work)/\(file)")
            }
        }

        func remember(in sweeps: Swift.String, run: Swift.String, started: Swift.String) throws(Fleet::Fleet.Error) {
            var kept: [Swift.String: [Sweep::Sweep.List.Kept.Line]] = [:]
            for file in try Fleet.Application.Sweep.Graph.entries(of: work).sorted() {
                guard let kind = Shard.kind(of: file) else { continue }
                for var line in try Sweep::Sweep.List.Kept(lines: try Fleet.Application.Sweep.lines("\(work)/\(file)")).lines {
                    if line.origin.run.isEmpty { line.origin = .init(run: run, at: started) }
                    kept[kind, default: []].append(line)
                }
            }
            let folder = "\(sweeps)/\(Self.folder)"
            try Fleet.Application.Compose.make(folder)
            try Fleet.Application.Compose.write("*.jsonl merge=union\n", at: "\(folder)/.gitattributes")
            for (kind, new) in kept.sorted(by: { $0.key < $1.key }) {
                let file = "\(folder)/\(kind).jsonl"
                var lines = try Sweep::Sweep.List.Kept(lines: try Fleet.Application.Sweep.lines(file))
                lines.keep(new)
                let text = try Fleet::Fleet.Error.configuring("the kept results of \(kind) are not written as JSON") { () throws(JSON.Error) in
                    try lines.text
                }
                try Fleet.Application.Sweep.Remember.write(text, at: file)
                print("\(Self.folder)/\(kind).jsonl keeps \(new.count) results of this list")
            }
        }

        func name(records folder: Swift.String, of run: Swift.String, most: Swift.Int = .max) throws(Fleet::Fleet.Error) -> Swift.Int {
            guard let id = run.split(separator: "/").last else { throw .configuration("--run \(run) names no run") }
            var named = 0
            for platform in try Fleet.Application.Sweep.Graph.entries(of: folder).sorted() where !platform.hasPrefix(".") {
                for file in try Fleet.Application.Sweep.Graph.entries(of: "\(folder)/\(platform)").sorted() where file.hasSuffix("-\(id).json") {
                    let record = "\(folder)/\(platform)/\(file)"
                    guard let object = try Fleet.Application.Sweep.read(record).object else { throw .configuration("\(record) is no record") }
                    let members = object.filter { $0.key != "list" }.map { ($0.key, $0.value) }
                    try Fleet.Application.Sweep.Remember.write(JSON.object([("list", .string(list.digest.hex))] + members).serialize() + "\n", at: record, most: most)
                    named += 1
                }
            }
            return named
        }
    }
#endif
