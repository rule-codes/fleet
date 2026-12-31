import Byte
import File_System
import Git
import Process
import Process_Current

@main struct Writer {
    let commit: Git.Object.ID?
    let package: Swift.String
    let output: Swift.String
    let engine: Swift.String
    let lower: (commit: Git.Object.ID?, package: Swift.String)?
}

extension Writer {
    static func main() {
        main([Swift.String](Swift.CommandLine.arguments.dropFirst()))
    }

    static func main(_ arguments: [Swift.String]) {
        guard let writer = Self(arguments) else {
            print(usage)
            Process.Exit.normal(2)
        }
        Process.Exit.normal(writer.run { print($0) })
    }
}

extension Writer {
    static let usage = "usage: Fleet Commit Writer <commit> <package> <output> [<engine identity> <engine commit> <engine package>]"

    init?(_ arguments: [Swift.String]) {
        var rest = arguments[...]
        guard arguments.count == 3 || arguments.count == 6,
            let commit = rest.popFirst(), let package = rest.popFirst(), let output = rest.popFirst()
        else { return nil }
        let engine = rest.popFirst()
        self.init(
            commit: Git.Object.ID(rawValue: commit),
            package: package,
            output: output,
            engine: engine ?? "",
            lower: rest.first.flatMap { commit in rest.last.map { (Git.Object.ID(rawValue: commit), $0) } }
        )
    }

    func run(saying say: (Swift.String) -> Swift.Void) -> Swift.Int32 {
        let own = Self.files(of: commit, at: package, saying: say)
        let below = lower.map { Self.files(of: $0.commit, at: $0.package, saying: say) }
        let listing = own.isEmpty || below?.isEmpty == true ? "" : own + (below ?? "")
        let text = source(listing: listing, resolved: Self.text(at: "\(package)/Package.resolved", saying: say))
        guard let file = File.Path(checking: output) else {
            say("Fleet Commit Writer: \(output) is not a path")
            return 1
        }
        do throws(File.System.Write.Atomic.Error) {
            try File(file).write.atomic(contentsOf: Swift.Array(text.utf8).map(Byte.init(bitPattern:)))
            return 0
        } catch {
            say("Fleet Commit Writer: cannot write \(file): \(error)")
            return 1
        }
    }

    static func files(of commit: Git.Object.ID?, at package: Swift.String, by git: Swift.String = "git", saying say: (Swift.String) -> Swift.Void) -> Swift.String {
        guard let commit else { return "" }
        do throws(Process.Error) {
            let read = try Process.Spawn.run(
                .init(
                    executable: git,
                    arguments: ["-c", "safe.directory=*", "-C", package, "ls-tree", "-r", commit.description, "--", "Sources", "Package.swift"],
                    stdin: .null,
                    stdout: .pipe,
                    stderr: .null
                )
            )
            guard read.status == .exited(code: 0), let listed = read.stdout else { return "" }
            return Swift.String(decoding: listed, as: Swift.UTF8.self)
        } catch {
            say("Fleet Commit Writer: cannot run git: \(error)")
            return ""
        }
    }

    static func text(at place: Swift.String, saying say: (Swift.String) -> Swift.Void) -> Swift.String {
        guard let path = File.Path(checking: place) else {
            say("Fleet Commit Writer: \(place) is not a path")
            return ""
        }
        guard File(path).stat.isFile else { return "" }
        return told(of: path, saying: say) { () throws(Either<File.System.Read.Full.Error, Never>) in
            try File(path).read.full { view in
                var bytes: [Swift.UInt8] = []
                for index in view.indices { bytes.append(Swift.UInt8(bitPattern: view[index])) }
                return Swift.String(decoding: bytes, as: Swift.UTF8.self)
            }
        }
    }

    static func told<Refusal: Swift.Error>(
        of path: File.Path,
        saying say: (Swift.String) -> Swift.Void,
        reading read: () throws(Refusal) -> Swift.String
    ) -> Swift.String {
        do throws(Refusal) {
            return try read()
        } catch {
            say("Fleet Commit Writer: cannot read \(path): \(error)")
            return ""
        }
    }

    func source(listing: Swift.String, resolved: Swift.String) -> Swift.String {
        """
        import Fleet
        import Git

        extension Fleet.Identity {
            /// What this binary was built from; a part is empty when the build could not read it.
            static let built = Fleet.Identity(
                commit: \(commit.map { "Git.Object.ID(rawValue: \"\($0)\")" } ?? "nil"),
                listing: \(Swift.String(reflecting: listing)),
                resolved: \(Swift.String(reflecting: resolved)),
                engine: "\(engine)"
            )
        }

        """
    }
}
