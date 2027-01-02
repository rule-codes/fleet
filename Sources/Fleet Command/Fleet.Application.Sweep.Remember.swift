#if Command
    import NIST_FIPS_180
    package import Command
    import Console
    import File_System
    import JSON
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Composition
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep {
        package struct Remember: Sendable, Command::Command.`Protocol` {
            package var work: Swift.String = "work"
            package var sweeps: Swift.String = "work/sweeps"
            package var platform: Swift.String = ""
            package var run: Swift.String = ""
            package var started: Swift.String = ""
            package var full: Swift.Bool = false

            package init() {}
        }
    }

    extension Fleet.Application.Sweep.Remember {
        static let most = 90_000_000

        static func write(_ text: Swift.String, at file: Swift.String, most: Swift.Int = Self.most) throws(Fleet::Fleet.Error) {
            let size = text.utf8.count
            guard size <= most else {
                throw .configuration("\(file) would be \(size) bytes, more than the \(most) it may be: GitHub refuses a push that holds a file above 100 MiB")
            }
            try Fleet.Application.Compose.write(text, at: file)
        }

        package static var configuration: Command::Command.Configuration {
            .init(
                name: "remember",
                abstract: "Keep the results of a sweep, so that a later one reuses those whose measurement key is unchanged.",
                discussion: """
                    It reads the results-*.jsonl of --work and writes results/<platform>.json in --sweeps, a checkout of \
                    the branch sweeps: the last few passes that prove something and failures of each repository, each \
                    with its key and the run and date it came from. A reused result is not kept again. A result that \
                    differs from the stored one with the same key is named in differences=<text> of GITHUB_OUTPUT, and neither is \
                    kept: the test is unstable, or the key misses an input. With --full it writes --started to full/<platform>, \
                    which says when everything was last measured. With <work>/list.json, a sweep of a list, it keeps instead each result \
                    and check the jobs left in <work>/keyed-<kind>--<shard>.jsonl in listed/<kind>.jsonl, for the next list, and writes the \
                    list's digest as list into each record of --run, which census record wrote before. A kept lint line has no sites: its \
                    counts and rules stay, and the line of the sweep that measured it has them. A file for the branch above \
                    \(most) bytes is not written. The exit status is 0, or 2 when a file could not be read or written.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.work, name: .long(.literal("work")), placeholder: "directory", help: .init(abstract: "The sweep's work directory (default: work)."))
                Command::Command.Option(\.sweeps, name: .long(.literal("sweeps")), placeholder: "directory", help: .init(abstract: "A checkout of the branch sweeps (default: work/sweeps)."))
                Command::Command.Option(\.platform, name: .long(.literal("platform")), placeholder: "platform", help: .init(abstract: "The platform of the sweep, as its record names it."))
                Command::Command.Option(\.run, name: .long(.literal("run")), placeholder: "address", help: .init(abstract: "The address of the workflow run."))
                Command::Command.Option(\.started, name: .long(.literal("started")), placeholder: "time", help: .init(abstract: "When the sweep started."))
                Command::Command.Flag(\.full, name: .long(.literal("full")), help: .init(abstract: "The sweep measured the whole fleet and reused nothing."))
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            do throws(Fleet::Fleet.Error) {
                guard !platform.isEmpty, !run.isEmpty else { throw .configuration("--platform and --run are needed") }
                if let listing = try Fleet.Application.Sweep.Listing(in: work) {
                    try listing.remember(in: sweeps, run: run, started: started)
                    let named = try listing.name(records: "\(sweeps)/records", of: run, most: Self.most)
                    guard named > 0 else { throw .configuration("\(sweeps)/records holds no record of \(run)") }
                    let posts = "\(work)/post/records"
                    if File.System.Stat.exists(at: try Fleet.Application.Compose.path(posts)) { _ = try listing.name(records: posts, of: run) }
                    print("\(named) records name the list \(listing.list.digest.hex)")
                    try Fleet.Application.Sweep.output(["differences="])
                    return
                }
                let file = "\(sweeps)/results/\(platform).json"
                var stored = Fleet::Fleet.Sweep.Stored()
                var measured: [Sweep::Sweep.Result] = []
                var kept = JSON.null
                if File.System.Stat.exists(at: try Fleet.Application.Compose.path(file)) { kept = try Fleet.Application.Sweep.read(file) }
                var lines: [JSON] = []
                for entry in try Fleet.Application.Sweep.Graph.entries(of: work).sorted() where entry.hasPrefix("results-") && entry.hasSuffix(".jsonl") {
                    lines += try Fleet.Application.Sweep.lines("\(work)/\(entry)")
                }
                do throws(JSON.Error) {
                    stored = try .init(json: kept)
                    for line in lines { measured.append(try .init(json: line)) }
                } catch {
                    throw .configuration("a result cannot be read: \(error)")
                }
                let differences = stored.keep(measured, origin: .init(run: run, at: started))
                try Fleet.Application.Compose.make("\(sweeps)/results")
                let text = try Fleet::Fleet.Error.configuring("the kept results of \(platform) are not written as JSON") { () throws(JSON.Error) in
                    try stored.text
                }
                try Self.write(text, at: file)
                if full {
                    try Fleet.Application.Compose.make("\(sweeps)/full")
                    try Fleet.Application.Compose.write(started + "\n", at: "\(sweeps)/full/\(platform)")
                }
                print("results/\(platform).json holds \(stored.results.count) repositories")
                try Fleet.Application.Sweep.output(["differences=\(differences.joined(separator: "; "))"])
            } catch {
                Console.Output.error("rule codes sweep remember: \(error)\n")
                Process.Exit.normal(2)
            }
        }
    }
#endif
