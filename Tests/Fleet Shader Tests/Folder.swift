#if Command && !os(Windows)
    import Foundation
    import Git
    import Git_Client

    final class Folder {
        let path: Swift.String

        init(_ files: [Swift.String: Swift.String] = [:]) throws {
            path = FileManager.default.temporaryDirectory.appending(path: "shader-\(UUID().uuidString)").path
            for (name, text) in files { try write(text, to: name) }
        }

        deinit { try? FileManager.default.removeItem(atPath: path) }

        func write(_ text: Swift.String, to name: Swift.String) throws {
            let file = URL(fileURLWithPath: "\(path)/\(name)")
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: file, atomically: false, encoding: .utf8)
        }

        func read(_ name: Swift.String) throws -> Swift.String { try Swift.String(contentsOfFile: "\(path)/\(name)", encoding: .utf8) }

        func tool(_ name: Swift.String, _ script: Swift.String) throws {
            try write("#!/bin/sh\necho \"\(name) $*\" >> '\(path)/calls'\n\(script)\n", to: "bin/\(name)")
            try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: "\(path)/bin/\(name)")
        }

        func remove(_ name: Swift.String) throws { try FileManager.default.removeItem(atPath: "\(path)/\(name)") }

        func commit(_ folder: Swift.String) throws {
            for arguments in [["init", "-q"], ["add", "-A"], ["-c", "user.name=t", "-c", "user.email=t@t", "-c", "commit.gpgsign=false", "commit", "-qm", "x"]] {
                let git = Foundation.Process()
                git.executableURL = URL(fileURLWithPath: Git.Client.installed)
                git.arguments = ["-C", "\(path)/\(folder)"] + arguments
                try git.run()
                git.waitUntilExit()
            }
        }
    }
#endif
