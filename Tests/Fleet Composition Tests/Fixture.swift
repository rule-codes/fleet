#if Command
    import File_System
    import Fleet
    import Package_Manager
    import Package_Manager_Model
    import Process

    @testable import Fleet_Composition

    enum Fixture {
        static let tools = Version.Tools(major: 6, minor: 4, patch: 0)

        static func folder(_ files: [Swift.String: Swift.String], _ body: (Swift.String) throws -> Swift.Void) throws {
            let anchor = try File.Path.Temporary.deterministic(prefix: "rule-composition-fixture", key: "", suffix: "")
            let root = File.Directory(try File.Path.Temporary.sibling(of: anchor, prefix: "rule-composition-fixture-"))
            try root.create.recursive()
            defer { try? root.delete.recursive() }
            for (path, text) in files { try write(text, at: "\(root.path)/\(path)") }
            try body("\(root.path)")
        }

        static func write(_ text: Swift.String, at path: Swift.String) throws {
            let folder = path.split(separator: "/", omittingEmptySubsequences: false).dropLast().joined(separator: "/")
            try File.Directory(File.Path(folder)).create.recursive()
            try File(File.Path(path)).write.atomic(text)
        }

        static func text(_ path: Swift.String) throws -> Swift.String { try Fleet.Composition.text(at: File.Path(path)) }

        static func exists(_ path: Swift.String) throws -> Swift.Bool { File.System.Stat.exists(at: try File.Path(path)) }

        static func member(
            _ name: Package.Name,
            at checkout: Swift.String,
            entries: [Swift.String] = ["Package.swift", "Sources"],
            _ manifest: Package.Manifest.Evaluation
        ) throws -> Fleet.Composition.Member {
            .init(name: name, checkout: File.Directory(try File.Path(checkout)), entries: entries, manifest: manifest)
        }

        static let dump = """
            {"name": "optics", "toolsVersion": {"_version": "6.4.0"}, "platforms": [], "products": [], "traits": [], "targets": [
            {"name": "Lens", "type": "regular", "dependencies": [], "exclude": [], "resources": [], "settings": []}], "dependencies": [
            {"sourceControl": [{"identity": "prisms", "location": {"remote": [{"urlString": "https://github.com/rule-codes/Prisms.git"}]},
            "requirement": {"branch": ["main"]}, "traits": []}]},
            {"sourceControl": [{"identity": "swift-nio", "location": {"remote": [{"urlString": "https://github.com/apple/swift-nio"}]},
            "requirement": {"range": [{"lowerBound": "2.0.0", "upperBound": "3.0.0"}]}, "traits": []}]},
            {"sourceControl": [{"identity": "mirror", "location": {"local": ["/mirror"]}, "requirement": {"exact": ["1.0.0"]}, "traits": []}]},
            {"fileSystem": [{"identity": "lenses", "path": "/checkouts/lenses", "traits": []}]},
            {"registry": [{"identity": "mona.link", "requirement": {"exact": ["1.0.0"]}, "traits": []}]}]}
            """

        static func manager(answering script: Swift.String, in root: Swift.String) throws -> Package.Manager {
            let written = "mkdir -p \"$1\" && printf '#!/bin/sh\\n%s\\n' \"$2\" > \"$1/swift\" && chmod +x \"$1/swift\""
            let output = try Process.Spawn.run(.init(executable: "/bin/sh", arguments: ["-c", written, "sh", "\(root)/tool", script], stdout: .pipe, stderr: .pipe))
            guard output.status == .exited(code: 0) else { throw Fleet.Error.process(Swift.String(decoding: output.stderr ?? [], as: Swift.UTF8.self)) }
            return .init(executable: "\(root)/tool/swift")
        }

        static func dumped(_ body: (Fleet.Composition.Member) throws -> Swift.Void) throws {
            try folder(["optics/Package.swift": "", "optics/Sources/Lens/Lens.swift": "", "tool/dump.json": dump]) { root in
                let manager = try manager(answering: "cat \(root)/tool/dump.json", in: root)
                try body(.init(checkout: File.Directory(File.Path("\(root)/optics")), manager: manager))
            }
        }
    }
#endif
