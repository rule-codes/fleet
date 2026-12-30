#if Command
    import File_System
    import JSON
    import Package_Manager_Model
    import Path
    import Process
    import Fleet
    import Fleet_Composition
    import Fleet_Fork

    extension Fleet.Application.Sweep.Part.Run {
        static let uncompiled = "its tests do not compile: "

        static func note(replaced files: [Swift.String]) -> Swift.String {
            files.isEmpty ? "" : "\n(measured with the fork's test files, or without them, where the original's do not compile here: \(files.joined(separator: ", ")))"
        }

        mutating func replace(
            uncompiled verdicts: [JSON],
            of fleet: Swift.String,
            in composed: Swift.String,
            logs: Swift.String
        ) async throws(Fleet::Fleet.Error) -> Swift.Bool {
            var isReplaced = false
            for verdict in verdicts where Swift.String(verdict["state"]) == "red" && Swift.String(verdict["detail"]).hasPrefix(Self.uncompiled) {
                let member = Swift.String(verdict["name"])
                let name = Self.repository(of: member, among: plan.tested)
                guard let fork = heads[name]?.fork, replaced[name, default: []].count < Fleet.Application.Fork.Oracle.rounds else { continue }
                let checkout = "\(fleet)/\(name)"
                let files = try Self.uncompiled(in: "\(composed)/logs", of: checkout, laid: "\(composed)/\(Fleet::Fleet.Composition.packages)/\(member)")
                guard !files.isEmpty else { continue }
                let failed = await Fleet.Application.Sweep.fetch([name], heads: [name: fork], into: "\(work)/forks")
                guard failed.isEmpty else {
                    print("the fork's test files are not at hand: \(failed.map(\.error).joined())")
                    continue
                }
                for file in files {
                    let isFirst = !replaced[name, default: []].contains(file)
                    let text = isFirst ? Fleet.Application.Fork.Surface.text("\(work)/forks/\(name)/\(file)") : nil
                    print("\(name): \(file) of the original does not compile here, \(text == nil ? "and is left out" : "and the fork's takes its place")")
                    try Fleet.Application.Compose.write(text ?? Self.empty, at: "\(checkout)/\(file)")
                    if isFirst { replaced[name, default: []].append(file) }
                }
                isReplaced = true
            }
            if isReplaced { try Self.move("\(composed)/logs", to: "\(logs)/original-\(Self.kept(in: logs).count + 1)") }
            return isReplaced
        }

        private static let empty = "// rule codes sweep part: the original's file does not compile here, and the fork has none that does.\n"

        private static func kept(in logs: Swift.String) -> [Swift.String] {
            Fleet.Application.Fork.Surface.entries(of: logs).filter { $0.hasPrefix("original-") }
        }

        static func uncompiled(
            in logs: Swift.String,
            of checkout: Swift.String,
            laid package: Swift.String
        ) throws(Fleet::Fleet.Error) -> [Swift.String] {
            let member = try Fleet::Fleet.Composition.Member(checkout: File.Directory(try Fleet.Application.Compose.path(checkout)))
            let folders = Swift.Set(
                member.tests.map { target in Swift.String((target.path?.string ?? "Tests").prefix { $0 != "/" }) }
            )
            let output = Fleet.Application.Fork.Surface.entries(of: logs).filter { $0.hasSuffix(".log") }
                .compactMap { Fleet.Application.Fork.Surface.text("\(logs)/\($0)") }.joined(separator: "\n")
            let round = Fleet::Fleet.Fork.Oracle.Round(output: output, status: .exited(code: 1), roots: [checkout: "", package: ""], tests: folders, number: 1)
            guard case .aside(_, let files) = round, files.allSatisfy(member.isTest) else { return [] }
            return files
        }
    }
#endif
