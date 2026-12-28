#if Command
    import File_System
    import Package_Manager
    import Package_Manager_Model
    import Process
    import Fleet
    import Fleet_Composition

    extension Fleet.Application.Fork.Oracle {
        static let keeper: Swift.String = "RuleForkOracle.swift"

        static func difference(of file: Swift.String, from theirs: Swift.String, to ours: Swift.String) async throws(Fleet::Fleet.Error) -> [Swift.String] {
            let arguments = [Package.Manager.launcher, "git", "diff", "--no-index", "--no-color", "--no-ext-diff", "--", "\(theirs)/\(file)", "\(ours)/\(file)"]
            let output = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) -> Process.Output in
                do throws(Process.Error) {
                    return try Process.Spawn.run(.init(executable: arguments[0], arguments: Swift.Array(arguments.dropFirst()), stdout: .pipe, stderr: .pipe))
                } catch {
                    throw .process("cannot run git diff on \(file): \(error)")
                }
            }
            switch output.status {
            case .exited(code: 0): return []
            case .exited(code: 1): break
            default: throw .process("git diff on \(file) ended \(output.status): \(Self.text(output.stderr))")
            }
            let lines = Self.text(output.stdout).split(separator: "\n", omittingEmptySubsequences: false).dropLast().drop { !$0.hasPrefix("@@") }
            return lines.isEmpty ? ["the two are not the same, and are no text"] : lines.map(Swift.String.init)
        }

        private static func text(_ bytes: [Swift.UInt8]?) -> Swift.String {
            Swift.String(decoding: [bytes].compactMap(\.self).joined(), as: Swift.UTF8.self)
        }

        static func files(of folder: Swift.String, in root: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String] {
            try Fleet.Application.Fork.Own.paths(of: root, under: folder, ending: [""]).filter { !$0.hasSuffix("/\(Self.keeper)") }
        }

        static func compare(_ folders: Swift.Set<Swift.String>, of clone: Swift.String, with checkout: Swift.String) async throws(Fleet::Fleet.Error) {
            for folder in folders.sorted() {
                for file in try Self.files(of: folder, in: clone) {
                    guard File(try Fleet.Application.Compose.path("\(checkout)/\(file)")).stat.exists else {
                        print("the fork has not the original's test file \(file)")
                        continue
                    }
                    let lines = try await Self.difference(of: file, from: clone, to: checkout)
                    guard !lines.isEmpty else { continue }
                    print("the fork's test file is not the original's: \(file)")
                    for line in lines { print("  | \(line)") }
                }
            }
        }

        static func replace(
            _ aside: [(file: Swift.String, text: Swift.String)],
            uncompiled: [Swift.String],
            in package: Swift.String,
            from checkout: Swift.String,
            originals: Swift.String
        ) async throws(Fleet::Fleet.Error) -> [Swift.String] {
            var replaced: [Swift.String] = []
            for (file, text) in aside where uncompiled.contains(file) {
                guard let ours = Fleet.Application.Fork.Surface.text("\(checkout)/\(file)") else { continue }
                guard ours != text else { continue }
                try Fleet.Application.Compose.make("\(originals)/\(file.split(separator: "/").dropLast().joined(separator: "/"))")
                try Fleet.Application.Compose.write(text, at: "\(originals)/\(file)")
                print("the original's test file does not compile at the original's own tag either, so the fork's file of that path is in its place: \(file)")
                for line in try await Self.difference(of: file, from: originals, to: checkout) { print("  | \(line)") }
                replaced.append(file)
            }
            guard !replaced.isEmpty else { return [] }
            for (file, text) in aside {
                let ours = replaced.contains(file) ? Fleet.Application.Fork.Surface.text("\(checkout)/\(file)") : nil
                try Fleet.Application.Compose.write(ours ?? text, at: "\(package)/\(file)")
            }
            return replaced
        }
    }
#endif
