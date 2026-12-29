import Byte
import File_System
import Process
import Process_Current

let arguments = [Swift.String](Swift.CommandLine.arguments.dropFirst())
guard arguments.count == 3 else {
    print("usage: Fleet Commit Writer <commit> <package> <output>")
    Process.Exit.normal(2)
}
var listing = ""
if !arguments[0].isEmpty {
    do throws(Process.Error) {
        let read = try Process.Spawn.run(
            .init(
                executable: "git",
                arguments: ["-c", "safe.directory=*", "-C", arguments[1], "ls-tree", "-r", arguments[0], "--", "Sources", "Package.swift"],
                stdin: .null,
                stdout: .pipe,
                stderr: .pipe
            )
        )
        if case .exited(0) = read.status { listing = Swift.String(decoding: read.stdout ?? [], as: Swift.UTF8.self) }
    } catch {
        print("Fleet Commit Writer: cannot run git: \(error)")
    }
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
    #if Command
        import Fleet

        extension Fleet.Application.Version {
            /// The commit of rule-codes/rule this rule was built from; empty when the build found no commit.
            static let built: Swift.String = "\(arguments[0])"

            /// The files of rule at that commit, as `git ls-tree -r` lists them; empty when git could not read them.
            static let listing: Swift.String = \(Swift.String(reflecting: listing))

            /// The Package.resolved of the build, which states the revision of each package; empty when there was none.
            static let resolved: Swift.String = \(Swift.String(reflecting: resolved))
        }
    #endif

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
