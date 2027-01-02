#if Command
    internal import Test
    internal import Test_Mutation
    package import Command
    import Console
    import JSON
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_Limits
    import Fleet_Reason

    extension Fleet.Application {
        @Memberwise
        package struct Break: Sendable, Command::Command.`Protocol` {
            package var build: Swift.String = ".build"
            package var bodies: Swift.Bool = false
            package var unrun: Swift.Bool = false
            package var json: Swift.Bool = false
            package var since: Swift.String = ""
            package var targets: [Swift.String] = []
            package var files: [Swift.String] = []
            package var most: Swift.Int = 0
            package var record: Swift.String = ""
            package var exported: Swift.Bool = false
            package var reasons: Swift.String = ""
            package var repository: Swift.String = ""
            package var state: Swift.Bool = false
        }
    }

    extension Fleet.Application.Break {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "break",
                abstract: "Say which code no test runs, and which small breaks of the code no test notices.",
                discussion: """
                    Run it in a package directory, on Linux (rule-codes/Issues#270, rules N1 and N2). It first runs the \
                    tests as rule codes coverage does and prints as unrun each stretch of a target between two \
                    branches that no test ran, with its text; a stretch inside another unrun one is counted and not \
                    printed. The right side of ??, && and || is a stretch of its own. The message of a trap, the body \
                    of a declaration that returns Never and what follows a while true or repeat while true without a break are left out. What an exit test ran has run, also where the process ends in a trap \
                    or in _exit, which skips the exit handlers that write the counters: the tests are linked with a handler that writes \
                    them first, so such a stretch is counted and needs no reason. Only the code \
                    between a trap and the end of its stretch is wrongly read as run. The body of a loop over a parameter \
                    pack, which the compiler does not count, has run when the code around the loop ran; a branch inside it has a count of its own.

                    It then breaks the code that ran, in a copy of the package: a comparison is shifted (< becomes <=, == \
                    becomes !=), a condition negated, a default returned in place of the value, a call deleted; at most \
                    one break per line, and no call deleted inside hash(into:) or in a helper that takes its hasher and that only \
                    hash(into:) reaches, in the package and in its tests. Code under an #if that this platform does not \
                    compile is not broken, nor is code under a name that the manifest does not mention, which no build of the tests sets; under any other condition that the platform alone does not decide it is. All breaks are in one release build, each \
                    behind a number that the tests read from \(Test::Test.Mutation.Switch.variable). A break that the compiler refuses is dropped and the \
                    build goes on. Where the compiler names no break but a declaration that holds some, or gives up on a long expression there, all breaks of that \
                    declaration are dropped and printed as not measured. No call is deleted that is an element of a result builder. The tests first run \(Trial.rounds.count) times with nothing broken, and a test that fails now and then \
                    is printed as unsteady and left out, since its failure says nothing about a break. A test that fails each time is run in a build without the numbers: where it passes, \
                    it tests what the numbers change, such as an optimization, and is printed and left out; where it fails, nothing is measured. The tests then run once per break, stopped by a limit on processor time and by the \
                    clock; a stopped run has noticed the break. The limits follow from one run with nothing broken; a package whose tests take more than \
                    \(Trial.longest) seconds, one after another, is not measured. Each run has a fifth of the memory of the machine, unless the tests need more with nothing broken. What a run started \
                    and left behind is ended with it: each process of its session or with its mark in the environment. A break that no test noticed is tried again in a debug build, \
                    where the tests under #if DEBUG and the asserts of the code exist; only what no test notices there either \
                    counts as unnoticed. The debug build is made, and its tests run once with nothing broken, before the first break is tried, \
                    so a package that is too slow there is refused at once. Where the debug build fails later, the breaks that no test noticed in the \
                    release build are printed as not tried in debug. Each break that no test notices is printed as unnoticed, \
                    with its file, line and change. Not broken are default arguments, macros, code inside a closure's \
                    return, a value whose type has no plain default, assert (a release build has none), reserveCapacity with the values that only feed it, a condition that decides nothing else and a \
                    reserve function of the package that does nothing else (they change only the speed), a call of CPU.Secret.mark or CPU.Secret.release that stands alone, which only tells rule codes secrets what is secret, a value that is read only for the debugDescription of an error, also through a private function that puts it there, the text an error writes in \
                    write(to:) as TextOutputStreamable and what only that text or its description reads, a bound in a \
                    precondition whose next condition reads an array or a span one past its end and traps, and an underestimatedCount that would become 0, which is a right estimate of any \
                    sequence.

                    Every target of the package is measured that is no test and no test support, a macro and one in no product too. \
                    A macro's code runs where a test calls it, not where the compiler expands it. A target whose code the tests are built without, \
                    or that holds no Swift file, is named on standard error as not measured, in the totals too; where that is all \
                    the code there is, the package could not be measured.

                    Where the tests of what is broken take more than \(Trial.longest) seconds, added up, each break is tried with the tests of \
                    the test files named for its file first (X Tests.swift and X+y Tests.swift for X.swift), and with the other test files, one \
                    after another, only where those do not notice it; the debug build then tries the survivors with the tests of their file \
                    alone. Each test file runs \(Trial.baselines) times with nothing broken first, and a test that fails there is left out. \
                    --file narrows the breaks to one source file, --most tries that many and --record keeps the verdicts in a file, so that \
                    a later run takes the next ones; delete the file when the tests changed.

                    Three ways narrow what is broken: --since breaks only on the lines that differ from where the checkout \
                    left the given commit (origin/main for what a push brings), --public only inside public and open \
                    declarations, and --target only in the target it names; repeat it for \
                    several. With --target the unrun code too is listed only there, and only a copy of the package is built that holds \
                    these targets, their tests, what those need and the programs under Tests that a test may start, so a package that is too large to be measured whole can be \
                    measured target by target. The tests that run are those of the test target named for the target (Kit Tests \
                    for Kit), and where it has none, those of each test target that names it as a dependency. The tests of another \
                    target do not run, and may still notice a break or run a stretch that is listed so. With --since, standard output has one line for each unnoticed break, with its file, line and \
                    change, and at the end their number, or that the changed lines under Sources held nothing to break; the rest goes to standard error, and --json is as without it. An unnoticed break is printed with a digest of the exact code of its declaration. A \
                    reason with the claim unnoticeable records why no test can or should notice it; the break is printed \
                    as reasoned once that reason counts. An unrun stretch has a place and a digest too, of the code of its \
                    declaration and where the stretch stands in it. A reason with the claim unreachable records why no \
                    input can reach it, such as a catch that the compiler asks for behind a call that cannot fail; the \
                    stretch is then printed as reasoned. Neither digest holds other declarations, so such a reason names \
                    the ones it rests on. Code that a test could reach gets a test, and code that can be written without \
                    the stretch is written so.

                    The run reads the checkout until its end, so do not edit it meanwhile: an edit can end the run as a package that does not build.

                    \(Fleet.Application.Reasons.help)

                    --bodies breaks whole bodies instead: each function that ran returns a default, or at once. --unrun \
                    stops after the unrun code. --json prints one JSON object per line, processor time in milliseconds. The findings do not change the exit status: it is 0, or 2 \
                    when the package could not be measured; the last object of --json then has the state unmeasured and the reason.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.build,
                    name: .long(.literal("build")),
                    placeholder: "directory",
                    help: .init(abstract: "The build directory (default: .build); the broken copy is under its folder break.")
                )
                Command::Command.Flag(
                    \.bodies,
                    name: .long(.literal("bodies")),
                    help: .init(abstract: "Break whole function bodies instead of small spots.")
                )
                Command::Command.Flag(
                    \.unrun,
                    name: .long(.literal("unrun")),
                    help: .init(abstract: "Only list the code that no test runs.")
                )
                Command::Command.Option(
                    \.since,
                    name: .long(.literal("since")),
                    placeholder: "commit",
                    help: .init(abstract: "Break only the lines that differ from where the checkout left the commit.")
                )
                Command::Command.Option<Self, Swift.String>.Many(
                    \.targets,
                    name: .long(.literal("target")),
                    placeholder: "target",
                    help: .init(abstract: "Break and list only the code of this target, with its own tests. Repeat it.")
                )
                Command::Command.Option<Self, Swift.String>.Many(
                    \.files,
                    name: .long(.literal("file")),
                    placeholder: "file",
                    help: .init(abstract: "Break only in this source file, given from the package's root. Repeat it.")
                )
                Command::Command.Option(
                    \.most,
                    name: .long(.literal("most")),
                    placeholder: "count",
                    help: .init(abstract: "Try at most this many breaks that the record does not hold yet.")
                )
                Command::Command.Option(
                    \.record,
                    name: .long(.literal("record")),
                    placeholder: "file",
                    help: .init(abstract: "Keep each break's verdict in this file and try no break it already holds.")
                )
                Command::Command.Flag(
                    \.exported,
                    name: .long(.literal("public")),
                    help: .init(abstract: "Break only inside public and open declarations.")
                )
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
                    help: .init(abstract: "Print one JSON object per line.")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            do throws(Fleet::Fleet.Error) {
                let root = try Fleet.Application.Test.Required.here(json: json).root
                var trial = try await Trial(root: root, build: build.hasPrefix("/") ? build : "\(root)/\(build)", bodies: bodies, exported: exported)
                if !targets.isEmpty { trial = try await trial.narrowed(to: targets) }
                let unknown = files.filter { trial.sources[$0] == nil }
                guard unknown.isEmpty else { throw .configuration("no source file that is measured is named \(unknown.joined(separator: ", "))") }
                trial.files = files
                trial.most = most
                if !record.isEmpty { trial.record = record.hasPrefix("/") ? record : "\(root)/\(record)" }
                let question = Fleet.Application.Reasons.Question(
                    command: "break",
                    root: root,
                    build: build,
                    file: reasons,
                    repository: repository,
                    claims: Fleet::Fleet.Reason.Claim.breaks
                )
                let slug = try await question.named(stating: state)
                trial.reasons = try await question.own().filter(trial.holds)
                if !since.isEmpty { trial.changes = try await trial.changes(since: since) }
                let regions = try await trial.regions()
                let stretches = trial.unrun(regions)
                let unmeasured = try trial.unmeasured(regions)
                if state, let slug {
                    var bare = stretches.found.map(\.identity).filter { stretches.judged.reason(at: $0) == nil }
                    let outcome = unrun ? nil : try await trial.tried(regions.all)
                    bare += outcome?.unnoticed.map(\.identity) ?? []
                    for row in Fleet.Application.Reasons.rows(bare, report: "break", of: slug) { print(row) }
                    if let failure = outcome?.failure { throw failure }
                    return
                }
                trial.show(trial.narrowed(regions), stretches, unmeasured, json: json)
                if unrun {
                    trial.show(unrun: stretches, json: json)
                } else {
                    var outcome = try await trial.tried(regions.all)
                    outcome.judged = outcome.judged.joined(stretches.judged)
                    outcome.unmeasured = unmeasured.map(\.target)
                    trial.show(outcome, unrun: stretches, json: json)
                    if let failure = outcome.failure { throw failure }
                }
            } catch {
                if json { print(JSON.object([("state", .string("unmeasured")), ("reason", .string("\(error)"))]).serialize()) }
                Console.Output.error("rule codes break: \(error)\n")
                Process.Exit.normal(2)
            }
        }
    }
#endif
