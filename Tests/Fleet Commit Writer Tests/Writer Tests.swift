import File_System
import Foundation
import Git
import Testing

@testable import Fleet_Commit_Writer

@Suite struct `Writer Tests` {
    final class Folder {
        let path = FileManager.default.temporaryDirectory.appending(path: "commit-writer-\(UUID().uuidString)").path

        init() throws { try FileManager.default.createDirectory(atPath: path, withIntermediateDirectories: true) }

        deinit { try? FileManager.default.removeItem(atPath: path) }

        func write(_ text: Swift.String, to name: Swift.String) throws {
            let file = URL(fileURLWithPath: "\(path)/\(name)")
            try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            try text.write(to: file, atomically: true, encoding: .utf8)
        }

        func text(_ name: Swift.String) -> Swift.String? { try? Swift.String(contentsOfFile: "\(path)/\(name)", encoding: .utf8) }

        func commit(_ package: Swift.String) throws -> Swift.String {
            let shell = Foundation.Process()
            let output = Pipe()
            shell.executableURL = URL(fileURLWithPath: "/bin/sh")
            shell.arguments = ["-c", "cd \"$0\" && git init -q && git add -A && git -c user.name=t -c user.email=t@t -c commit.gpgsign=false commit -qm x && git rev-parse HEAD", "\(path)/\(package)"]
            shell.standardOutput = output
            try shell.run()
            let said = output.fileHandleForReading.readDataToEndOfFile()
            shell.waitUntilExit()
            return Swift.String(decoding: said, as: Swift.UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    static func written(_ arguments: [Swift.String]) throws -> (code: Swift.Int32, said: [Swift.String]) {
        var said: [Swift.String] = []
        let code = try #require(Writer(arguments)).run { said.append($0) }
        return (code, said)
    }

    @Test func `three arguments name a package, six its engine too, and any other number is refused`() throws {
        let (commit, below) = (Swift.String(repeating: "c", count: 40), Swift.String(repeating: "d", count: 40))
        let alone = try #require(Writer([commit, "p", "o"]))
        #expect(alone.commit == Git.Object.ID(rawValue: commit))
        #expect([alone.package, alone.output, alone.engine] == ["p", "o", ""])
        #expect(alone.lower == nil)
        let both = try #require(Writer([commit, "p", "o", "fleet", below, "q"]))
        #expect(both.engine == "fleet")
        #expect(both.lower?.commit == Git.Object.ID(rawValue: below))
        #expect(both.lower?.package == "q")
        for count in [0, 2, 4, 5, 7] { #expect(Writer(Swift.Array(repeating: "x", count: count)) == nil) }
    }

    @Test func `the file states the commit, the files of the package and of its engine, and the pins`() throws {
        let folder = try Folder()
        try folder.write("// own\n", to: "own/Sources/A.swift")
        try folder.write("// own\n", to: "own/README.md")
        try folder.write("{\"pins\":[]}", to: "own/Package.resolved")
        try folder.write("// lower\n", to: "lower/Package.swift")
        let (own, lower) = (try folder.commit("own"), try folder.commit("lower"))
        let written = try Self.written([own, "\(folder.path)/own", "\(folder.path)/built.swift", "fleet", lower, "\(folder.path)/lower"])
        #expect(written.code == 0)
        #expect(written.said.isEmpty)
        let text = try #require(folder.text("built.swift"))
        #expect(text.hasPrefix("import Fleet\nimport Git\n\nextension Fleet.Identity {\n"))
        #expect(text.contains("        commit: Git.Object.ID(rawValue: \"\(own)\"),\n"))
        #expect(text.contains("\\tSources/A.swift\\n") && text.contains("\\tPackage.swift\\n"))
        #expect(!text.contains("README.md"))
        #expect(text.contains("        resolved: \"{\\\"pins\\\":[]}\",\n"))
        #expect(text.hasSuffix("        engine: \"fleet\"\n    )\n}\n"))

        let alone = try Self.written([own, "\(folder.path)/own", "\(folder.path)/alone.swift"])
        #expect(alone.code == 0)
        #expect(folder.text("alone.swift")?.contains("\\tSources/A.swift\\n") == true)
    }

    @Test func `with the files of one of the two missing there is no listing`() throws {
        let folder = try Folder()
        try folder.write("// own\n", to: "own/Package.swift")
        let own = try folder.commit("own")
        for (commit, lower) in [(own, ""), ("", own)] {
            _ = try Self.written([commit, "\(folder.path)/own", "\(folder.path)/built.swift", "fleet", lower, "\(folder.path)/own"])
            let text = try #require(folder.text("built.swift"))
            #expect(text.contains("        listing: \"\",\n        resolved: \"\",\n"))
        }
    }

    @Test func `a commit git does not know gives no files, and a git that does not start says so`() throws {
        let folder = try Folder()
        var said: [Swift.String] = []
        let absent = Git.Object.ID(rawValue: Swift.String(repeating: "0", count: 40))
        #expect(Writer.files(of: absent, at: folder.path) { said.append($0) } == "")
        #expect(said.isEmpty)
        #expect(Writer.files(of: absent, at: folder.path, by: "\(folder.path)/no-git") { said.append($0) } == "")
        #expect(said.count == 1 && said[0].hasPrefix("Fleet Commit Writer: cannot run git: "))
    }

    @Test func `the program ends with 2 and says how it is used where its arguments are none, and with the outcome where they are`() async throws {
        let refused = await #expect(processExitsWith: .exitCode(2), observing: [\.standardOutputContent]) { await Writer.main() }
        #expect(Swift.String(decoding: try #require(refused).standardOutputContent, as: Swift.UTF8.self) == Writer.usage + "\n")
        let folder = try Folder()
        await #expect(processExitsWith: .success) { [path = folder.path as Swift.String] in Writer.main(["", path, "\(path)/built.swift"]) }
        #expect(folder.text("built.swift")?.contains("commit: nil") == true)
        let failed = await #expect(processExitsWith: .exitCode(1), observing: [\.standardOutputContent]) { [path = folder.path as Swift.String] in
            Writer.main(["", path, "\(path)/none/built.swift"])
        }
        #expect(Swift.String(decoding: try #require(failed).standardOutputContent, as: Swift.UTF8.self).hasPrefix("Fleet Commit Writer: cannot write "))
    }

    struct Refusal: Swift.Error {}

    static func refuse() throws(Refusal) -> Swift.String { throw Refusal() }

    @Test func `pins that cannot be read say so, and are none`() {
        var said: [Swift.String] = []
        let text = Writer.told(of: "/p/Package.resolved", saying: { said.append($0) }, reading: Self.refuse)
        #expect(text.isEmpty)
        #expect(said == ["Fleet Commit Writer: cannot read /p/Package.resolved: Refusal()"])
    }

    @Test func `what is no path or cannot be written ends with 1, and says which`() throws {
        let folder = try Folder()
        let none = try Self.written(["", "a\0b", "a\0c"])
        #expect(none.code == 1)
        #expect(none.said == ["Fleet Commit Writer: a\0b/Package.resolved is not a path", "Fleet Commit Writer: a\0c is not a path"])
        let closed = try Self.written(["", folder.path, "\(folder.path)/none/built.swift"])
        #expect(closed.code == 1)
        #expect(closed.said.first?.hasPrefix("Fleet Commit Writer: cannot write ") == true)
    }
}
