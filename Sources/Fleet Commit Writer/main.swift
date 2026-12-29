import Byte
import File_System
import Process
import Process_Current

let arguments = [Swift.String](Swift.CommandLine.arguments.dropFirst())
guard arguments.count == 3 || arguments.count == 6 else {
    print("usage: Fleet Commit Writer <commit> <package> <output> [<engine identity> <engine commit> <engine package>]")
    Process.Exit.normal(2)
}

func files(of commit: Swift.String, at package: Swift.String) -> Swift.String {
    guard !commit.isEmpty else { return "" }
    do throws(Process.Error) {
        let read = try Process.Spawn.run(
            .init(
                executable: "git",
                arguments: ["-c", "safe.directory=*", "-C", package, "ls-tree", "-r", commit, "--", "Sources", "Package.swift"],
                stdin: .null,
                stdout: .pipe,
                stderr: .pipe
            )
        )
        if case .exited(0) = read.status { return Swift.String(decoding: read.stdout ?? [], as: Swift.UTF8.self) }
    } catch {
        print("Fleet Commit Writer: cannot run git: \(error)")
    }
    return ""
}

let engine = arguments.count == 6 ? arguments[3] : ""
var listing = files(of: arguments[0], at: arguments[1])
if arguments.count == 6 {
    let lower = files(of: arguments[4], at: arguments[5])
    listing = listing.isEmpty || lower.isEmpty ? "" : listing + lower
}
var resolved = ""
do throws(Path::Path.Error) {
    let named = "\(arguments[1])/Package.resolved"
    let path = try File.Path(named)
    if File(path).stat.isFile {
        do {
            resolved = try File(path).read.full { view in
                Swift.String(decoding: view.indices.map { Swift.UInt8(bitPattern: view[$0]) }, as: Swift.UTF8.self)
            }
        } catch {
            print("Fleet Commit Writer: cannot read \(path): \(error)")
        }
    }
} catch {
    print("Fleet Commit Writer: \(arguments[1]) is not a path: \(error)")
}
let text = """
    import Fleet

    extension Fleet.Identity {
        /// What this binary was built from; a part is empty when the build could not read it.
        static let built = Fleet.Identity(
            commit: "\(arguments[0])",
            listing: \(Swift.String(reflecting: listing)),
            resolved: \(Swift.String(reflecting: resolved)),
            engine: "\(engine)"
        )
    }

    """
let output: File.Path
do throws(Path::Path.Error) {
    output = try File.Path(arguments[2])
} catch {
    print("Fleet Commit Writer: \(arguments[2]) is not a path: \(error)")
    Process.Exit.normal(1)
}
do throws(File.System.Write.Atomic.Error) {
    try File(output).write.atomic(contentsOf: Swift.Array(text.utf8).map(Byte.init(bitPattern:)))
} catch {
    print("Fleet Commit Writer: cannot write \(output): \(error)")
    Process.Exit.normal(1)
}
