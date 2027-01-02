#if Command
    internal import Source_Identity
    internal import Source
    internal import Source_Swift
    internal import Source_Swift_Safety
    package import Command
    import Console
    import JSON
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Reason

    extension Fleet.Application {
        package struct Waivers: Sendable, Command::Command.`Protocol` {
            package var reasons: Swift.String
            package var json: Swift.Bool
            package var repository: Swift.String = ""
            package var state: Swift.Bool = false

            package init(reasons: Swift.String = "", json: Swift.Bool = false) {
                self.reasons = reasons
                self.json = json
            }
        }
    }

    extension Fleet.Application.Waivers {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "waivers",
                abstract: "List each place where the package's own code opts out of the compiler's check for data races.",
                discussion: """
                    Run it in a package directory (rule-codes/Issues#119). It reads the Swift files git holds here, \
                    tests and manifests included, and lists: an `@unchecked` conformance (and `UnsafeSendable`), \
                    `nonisolated(unsafe)`, `@preconcurrency`, a call of `assumeIsolated`, an `unsafeBitCast` to a \
                    function type that is no C function pointer or to a type that names Sendable, the underscored \
                    unsafe concurrency attributes, a language mode or compiler flag of a manifest that leaves the \
                    check off, and an opt-out a macro writes. It reads syntax, not types: a cast through a generic \
                    parameter or a type of another package is not seen. Each place has a digest, made of its kind, its \
                    line and the exact text it is bound to: every declaration and extension of the type for a \
                    conformance and for a member's `nonisolated(unsafe)`, else the declaration that holds it. \
                    The claim of a reason is the rule that \
                    makes it safe: lock (all mutable state is used under one lock), atomic (only by atomic operations), \
                    immutable (nothing is written after sharing), owned (one holder at a time; it moves), confined (one \
                    thread or actor uses it), synchronized (what is wrapped synchronizes by itself), runtime (a check \
                    traps when the claim is wrong), upstream (a module from outside says nothing about concurrency) or caller (the caller of an API marked \
                    unsafe keeps it safe). It reports and gates nothing. --json prints instead \
                    one JSON object per place and per reason that does not count, and a last one with the numbers of places and reasons. The exit status is 0 when it ran, and 2 when it could not run.

                    \(Fleet.Application.Reasons.help)
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.reasons,
                    name: .long(.literal("reasons")),
                    placeholder: "file",
                    help: .init(abstract: "\(Fleet.Application.Reasons.options.reasons)")
                )
                Command::Command.Option(
                    \.repository,
                    name: .long(.literal("repository")),
                    placeholder: "owner/name",
                    help: .init(abstract: "\(Fleet.Application.Reasons.options.repository)")
                )
                Command::Command.Flag(
                    \.state,
                    name: .long(.literal("state")),
                    help: .init(abstract: "\(Fleet.Application.Reasons.options.state)")
                )
                Command::Command.Flag(
                    \.json,
                    name: .long(.literal("json")),
                    help: .init(abstract: "Print one JSON object per place.")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let code: Swift.Int32
            do throws(Fleet::Fleet.Error) {
                try await report()
                code = 0
            } catch {
                Console.Output.error("rule codes waivers: \(error)\n")
                code = 2
            }
            Process.Exit.normal(code)
        }

        private func report() async throws(Fleet::Fleet.Error) {
            let listed = try await Fleet.Application.Sweep.Lint.run(["git", "ls-files", "-z", "--", "*.swift"])
            guard listed.code == 0 else { throw .process("git ls-files failed: \(listed.err.suffix(800))") }
            var sources: [Source::Source.Swift.Safety.File] = []
            for path in listed.out.split(separator: "\0").map(Swift.String.init).sorted() {
                let file = try Fleet.Application.Compose.path(path)
                sources.append(.init(path: file, text: try Fleet.Application.Rename.text(at: file)))
            }
            let places = Source::Source.Swift.Safety.Waiver.places(in: sources)
            let question = Fleet.Application.Reasons.Question(
                command: "waivers",
                root: ".",
                build: ".build",
                file: reasons,
                repository: repository,
                claims: Fleet::Fleet.Reason.Claim.waivers
            )
            let judged = Fleet::Fleet.Reason.Judged(try await question.own(), at: Swift.Set(places.map(\.identity)))
            if state {
                let bare = places.map(\.identity).filter { judged.reason(at: $0) == nil }
                for row in Fleet.Application.Reasons.rows(bare, report: "waivers", of: try await question.slug()) { print(row) }
                return
            }
            let shared = Fleet.Application.Reasons.shared(places.map(\.identity))
            var lists: [Swift.String] = []
            for place in places {
                if json {
                    let reason = judged.reason(at: place.identity)
                    let list = reason == nil ? "unreasoned" : "reasoned"
                    lists.append(list)
                    let head = Fleet.Application.Reasons.place(
                        "waivers",
                        list: list,
                        at: place.identity,
                        file: place.file.description,
                        line: place.line,
                        code: place.text,
                        shared: shared
                    )
                    print(
                        JSON.object(
                            head + [
                                ("kind", .string(place.kind.rawValue)), ("subject", .string(place.subject)),
                                ("claim", .string(reason?.claim.spelled ?? "")), ("reason", .string(reason?.text ?? "")),
                                ("fault", .string(judged.fault(at: place.identity)?.spelled ?? "")),
                            ]
                        ).serialize()
                    )
                } else {
                    print("\(place.file):\(place.line)\t\(place.kind.rawValue)\t\(place.identity.name)\t\(place.identity.digest)\t\(judged.said(at: place.identity))")
                }
            }
            if json {
                for line in Fleet.Application.Reasons.refused(judged, json: true) { print(line) }
                print(JSON.object(Fleet.Application.Reasons.closing(lists, judged)).serialize())
            } else {
                for line in Fleet.Application.Reasons.lines(judged, json: false) { print(line) }
            }
            if !json {
                let explained = places.count { judged.reason(at: $0.identity) != nil }
                print("\(places.count) opt-outs in \(sources.count) files, \(explained) with a reason that counts")
            }
        }
    }
#endif
