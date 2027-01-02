#if Command && !os(Windows)
    import Command
    import Fleet
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Secrets.Run Tests` {
        typealias Run = Fleet.Application.Secrets.Run

        static let origin = Fleet.Application.Secrets.Origin(folder: "Release", compiler: "Swift version 6.4.4")

        static func stack(_ frames: [(path: Swift.String, line: Swift.Int, function: Swift.String)]) -> Swift.String {
            "<stack>\n"
                + frames.map { frame in
                    let end = frame.path.lastIndex(of: "/") ?? frame.path.startIndex
                    return """
                          <frame>
                            <ip>0x1</ip>
                            <fn>\(frame.function)</fn>
                            <dir>\(frame.path[..<end])</dir>
                            <file>\(frame.path[end...].dropFirst())</file>
                            <line>\(frame.line)</line>
                          </frame>

                        """
                }.joined() + "</stack>\n"
        }

        static func error(_ kind: Swift.String, _ stack: Swift.String, origin: Swift.String? = nil) -> Swift.String {
            "<error>\n  <kind>\(kind)</kind>\n  <what>a &lt;value&gt;</what>\n\(stack)"
                + (origin.map { "  <auxwhat>Uninitialised value was created by a client request</auxwhat>\n\($0)" } ?? "") + "</error>\n"
        }

        static func shim(_ line: Swift.Int) -> (path: Swift.String, line: Swift.Int, function: Swift.String) { ("/work/cpu/Sources/CPU Shims/include/secret.h", line, "?") }

        static func kit(_ line: Swift.Int) -> (path: Swift.String, line: Swift.Int, function: Swift.String) { ("/work/kit/Sources/Kit/Kit.swift", line, "$s3Kit") }

        static func test(_ line: Swift.Int) -> (path: Swift.String, line: Swift.Int, function: Swift.String) { ("/work/kit/Tests/Kit Tests/Kit Tests.swift", line, "test") }

        static let marking = stack([shim(5), kit(10), test(1)])

        static let marked = error("ClientCheck", marking, origin: marking)

        static func log(_ errors: Swift.String...) -> Swift.String { errors.joined() + "<state>FINISHED</state>\n" }

        static func entry(_ kind: Fleet.Application.Secrets.Entry.Kind, _ line: Swift.Int) -> Fleet.Application.Secrets.Entry {
            .init(kind: kind, function: "Kit", line: "Sources/Kit/Kit.swift:\(line)", what: "")
        }

        @Test func `a branch, an address and a release below a call of the package are each named with their line and mark`() throws {
            let run = try Run(
                Self.log(
                    Self.marked,
                    Self.error("UninitCondition", Self.stack([Self.kit(20), Self.test(1)]), origin: Self.marking),
                    Self.error("UninitValue", Self.stack([("/lib/string.c", 3, "memcpy"), Self.kit(21), Self.test(1)]), origin: Self.marking),
                    Self.error("SyscallParam", Self.stack([Self.kit(22), Self.test(1)]), origin: Self.marking),
                    Self.error("ClientCheck", Self.stack([Self.shim(9), Self.kit(30), Self.test(1)]), origin: Self.marking)
                )
            )
            #expect(run.marks == ["Sources/Kit/Kit.swift:10"])
            #expect(run.releases == ["Sources/Kit/Kit.swift:30"])
            #expect(
                run.steps == [
                    .init(kind: .branch, line: "Sources/Kit/Kit.swift:20", function: "$s3Kit", what: "", mark: "Sources/Kit/Kit.swift:10", earlier: nil),
                    .init(kind: .address, line: "Sources/Kit/Kit.swift:21", function: "$s3Kit", what: "", mark: "Sources/Kit/Kit.swift:10", earlier: nil),
                    .init(kind: .unknown, line: "Sources/Kit/Kit.swift:22", function: "$s3Kit", what: "a <value>", mark: "Sources/Kit/Kit.swift:10", earlier: nil),
                ]
            )
            #expect(run.isProven)
            #expect(!run.isClean)
        }

        @Test func `a mark and a release whose inlined line of secret.h valgrind gives the file of their caller stand at the line of the call`() throws {
            func request(_ shim: Swift.Int, at line: Swift.Int) -> Swift.String {
                Self.stack([Self.kit(shim), ("/<compiler-generated>", 0, "mark"), Self.kit(line), Self.test(1)])
            }
            let mark = request(58, at: 60)
            let run = try Run(Self.log(Self.error("ClientCheck", mark, origin: mark), Self.error("ClientCheck", request(52, at: 70), origin: mark)))
            #expect(run.marks == ["Sources/Kit/Kit.swift:60"])
            #expect(run.releases == ["Sources/Kit/Kit.swift:70"])
            #expect(run.unseen.isEmpty)
            #expect(try Run(Self.log(Self.error("ClientCheck", mark, origin: mark))).unseen == ["Sources/Kit/Kit.swift:60"])
        }

        @Test func `a mark in a function without lines is a mark at the line that calls it`() throws {
            let mark = { (address: Swift.String) in
                "<stack>\n<frame>\n<ip>\(address)</ip>\n<fn>$s3KitTm</fn>\n</frame>\n"
                    + "<frame>\n<ip>0x9</ip>\n<fn>$s3Kit</fn>\n<dir>/work/kit/Sources/Kit</dir>\n<file>Kit.swift</file>\n<line>32</line>\n</frame>\n</stack>\n"
            }
            let run = try Run(Self.log(Self.error("ClientCheck", mark("0x2"), origin: mark("0x1"))))
            #expect(run.marks == ["Sources/Kit/Kit.swift:32"])
            #expect(run.releases.isEmpty)
        }

        @Test func `a step in the test's own code is counted, and shows that the secret arrived`() throws {
            let run = try Run(Self.log(Self.marked, Self.error("UninitCondition", Self.stack([Self.test(2), Self.kit(4)]), origin: Self.marking)))
            #expect(run.elsewhere == 1)
            #expect(run.steps.isEmpty)
            #expect(run.isClean)
        }

        @Test func `a mark of which nothing is seen proves nothing`() throws {
            let run = try Run(Self.log(Self.marked))
            #expect(run.unseen == ["Sources/Kit/Kit.swift:10"])
            #expect(!run.isProven)
            #expect(!run.isClean)
            let lines = Fleet.Application.Secrets.lines("kit", run, from: Self.origin, unrun: [], names: [:], json: false)
            #expect(
                lines.first == "kit (Release, Swift version 6.4.4): 1 marks ran; 0 lines depended on a secret (branch 0, address 0); 0 unknown; 0 traps; 0 releases; 0 reports in the tests' own code"
            )
            #expect(lines.contains { $0.hasPrefix("    mark Sources/Kit/Kit.swift:10: nothing was seen") })
            #expect(lines.last?.hasPrefix("not proven: ") == true)
        }

        @Test func `a secret that a test hands back to the package is named with the call it came from`() throws {
            let run = try Run(Self.log(Self.marked, Self.error("UninitCondition", Self.stack([Self.kit(20), Self.test(7)]), origin: Self.marking)))
            #expect(run.steps.first?.earlier == "Tests/Kit Tests/Kit Tests.swift:1")
            let lines = Fleet.Application.Secrets.lines("kit", run, from: Self.origin, unrun: [], names: ["$s3Kit": "Kit.open()"], json: false)
            #expect(
                lines.contains(
                    "    branch Sources/Kit/Kit.swift:20 in Kit.open(); marked at Sources/Kit/Kit.swift:10 by an earlier call, Tests/Kit Tests/Kit Tests.swift:1; the reading does not name it"
                )
            )
        }

        @Test func `a step whose file valgrind cannot name is not taken for the test's own`() throws {
            let run = try Run(Self.log(Self.marked, Self.error("UninitCondition", Self.stack([("/???", 20, "?"), Self.test(1)]), origin: Self.marking)))
            #expect(run.elsewhere == 0)
            #expect(run.steps.count == 1)
        }

        @Test func `a mark whose inlined frames valgrind leaves out is placed by its function`() throws {
            let shim = (path: Self.shim(5).path, line: 5, function: "$s3Kit")
            let marking = Self.stack([shim]).replacing("0x1", with: "0x2").replacing("</stack>\n", with: "") + Self.stack([Self.test(1)]).replacing("<stack>\n", with: "")
            let run = try Run(
                Self.log(
                    Self.error("ClientCheck", marking, origin: marking),
                    Self.error("UninitCondition", Self.stack([Self.kit(20), Self.test(1)]), origin: marking)
                )
            )
            #expect(run.marks == ["an unnamed line of $s3Kit"])
            #expect(run.isProven)
            #expect(run.steps.first?.mark == "an unnamed line of $s3Kit")
            let lines = Fleet.Application.Secrets.lines("kit", run, from: Self.origin, unrun: [], names: ["$s3Kit": "Kit.open()"], json: false)
            #expect(lines.contains { $0.contains("; marked at an unnamed line of Kit.open()") })
        }

        @Test func `a crash of valgrind is told apart from a test that failed`() {
            let crash = "==7== VALGRIND INTERNAL ERROR: Valgrind received a signal 11 (SIGSEGV) - exiting\n"
            #expect(Run.failure(crash) == "valgrind itself crashed, so nothing is known of the tests")
            #expect(Run.failure("error: 1 test failed\n") == "the tests did not pass under valgrind")
        }

        @Test func `a value without a mark that was never set is unknown and never passes`() throws {
            let run = try Run(Self.log(Self.marked, Self.error("UninitCondition", Self.stack([Self.kit(20), Self.test(1)]))))
            #expect(run.steps.first?.kind == .unknown)
            #expect(run.steps.first?.mark == nil)
            #expect(run.steps.first?.what == "a <value>")
        }

        static func unmarked(_ kind: Swift.String, reading: Swift.String, allocating: Swift.String) -> Swift.String {
            let frames = { (first: Swift.String, second: Swift.String) in
                "<stack>\n<frame>\n<obj>\(first)</obj>\n<fn>\(second)</fn>\n</frame>\n"
                    + "<frame>\n<fn>$s3Kit</fn>\n<dir>/work/kit/Sources/Kit</dir>\n<file>Kit.swift</file>\n<line>20</line>\n</frame>\n</stack>\n"
            }
            return "<error>\n<kind>\(kind)</kind>\n<what>a value</what>\n" + frames(reading, "swift_initStructMetadata")
                + "<auxwhat>Uninitialised value was created by a heap allocation</auxwhat>\n" + frames(reading, allocating) + "</error>\n"
        }

        @Test func `the runtime reading its own type metadata is noise, and a leak of memory is no report`() throws {
            let runtime = Self.unmarked("UninitCondition", reading: "/swift/libswiftCore.so", allocating: "_ZN5swift17MetadataAllocator8AllocateEmm")
            let leak = Self.error("Leak_PossiblyLost", Self.stack([Self.kit(18), Self.test(1)]))
            let clean = Self.error("UninitCondition", Self.stack([Self.test(2), Self.kit(4)]), origin: Self.marking)
            let run = try Run(Self.log(Self.marked, clean, runtime, leak))
            #expect(run.steps.isEmpty)
            #expect(run.runtime == ["Sources/Kit/Kit.swift:20"])
            #expect(run.errors == 3)
            #expect(run.isClean)
            let lines = Fleet.Application.Secrets.lines("kit", run, from: Self.origin, unrun: [], names: [:], json: false)
            #expect(lines.contains { $0.hasPrefix("    noise Sources/Kit/Kit.swift:20: ") })
        }

        @Test(arguments: [("/work/kit/.build/Kit", "_ZN5swift17MetadataAllocator8AllocateEmm"), ("/swift/libswiftCore.so", "swift_allocObject")])
        func `a value never set that the build reads, or that is no type metadata, stays unknown`(reading: Swift.String, allocating: Swift.String) throws {
            let run = try Run(Self.log(Self.marked, Self.unmarked("UninitCondition", reading: reading, allocating: allocating)))
            #expect(run.runtime.isEmpty)
            #expect(run.steps.map(\.kind) == [.unknown])
        }

        static func destroyed(_ function: Swift.String, origin: Swift.String? = nil) -> Swift.String {
            error(
                "UninitCondition",
                stack([("//<compiler-generated>", 0, function), kit(20), test(1)]),
                origin: origin
            )
        }

        @Test(arguments: ["$s3Kit6SearchVwxx", "$s3Kit6SearchVWOh"])
        func `a destroy the compiler wrote that no mark reaches is noise`(function: Swift.String) throws {
            let clean = Self.error("UninitCondition", Self.stack([Self.test(2), Self.kit(4)]), origin: Self.marking)
            let run = try Run(Self.log(Self.marked, clean, Self.destroyed(function)))
            #expect(run.steps.isEmpty)
            #expect(run.destroys == ["Sources/Kit/Kit.swift:20"])
            #expect(run.isClean)
            let lines = Fleet.Application.Secrets.lines("kit", run, from: Self.origin, unrun: nil, names: [:], json: false)
            #expect(lines.contains { $0.hasPrefix("    noise Sources/Kit/Kit.swift:20: a destroy ") })
        }

        @Test func `a destroy that a marked secret reaches, and any other function the compiler wrote, still fail`() throws {
            let secret = try Run(Self.log(Self.marked, Self.destroyed("$s3Kit6SearchVwxx", origin: Self.marking)))
            #expect(secret.destroys.isEmpty)
            #expect(secret.steps.map(\.kind) == [.branch])
            let equality = try Run(Self.log(Self.marked, Self.destroyed("$s3Kit6SearchV2eeoiySbAC_ACtFZ")))
            #expect(equality.destroys.isEmpty)
            #expect(equality.steps.map(\.kind) == [.unknown])
        }

        @Test func `a test run is preloaded, and runs one test at a time`() {
            let environment = Run.environment(preloading: "/tmp/sigsuspend.so")
            #expect(environment.first == "env")
            #expect(environment.contains("SWT_EXPERIMENTAL_MAXIMUM_PARALLELIZATION_WIDTH=1"))
            #expect(environment.contains("LD_PRELOAD=/tmp/sigsuspend.so"))
        }

        @Test func `the runs of two test runners are one, and a mark seen in either is seen`() throws {
            var run = try Run(Self.log(Self.marked))
            run.add(try Run(Self.log(Self.marked, Self.error("UninitCondition", Self.stack([Self.test(2), Self.kit(4)]), origin: Self.marking))))
            #expect(run.marks.count == 1)
            #expect(run.unseen.isEmpty)
            #expect(run.elsewhere == 1)
            #expect(run.errors == 2)
            #expect(run.isClean)
        }

        @Test func `the two checks are laid beside each other, line by line`() throws {
            let run = try Run(
                Self.log(
                    Self.marked,
                    Self.error("UninitCondition", Self.stack([Self.kit(20), Self.test(1)]), origin: Self.marking),
                    Self.error("UninitCondition", Self.stack([Self.kit(21), Self.test(1)]), origin: Self.marking)
                )
            )
            let read = [Self.entry(.branch, 20), Self.entry(.trap, 21), Self.entry(.address, 40), Self.entry(.release, 41)]
            let judged = run.judged(read)
            #expect(judged.steps.allSatisfy { $0.isRead })
            #expect(judged.steps.contains { $0.kind == .trap && $0.line.hasSuffix(":21") })
            #expect(judged.unrun(read) == [Self.entry(.address, 40)])
            #expect(run.judged([Self.entry(.trap, 20), Self.entry(.trap, 21)]).isClean)
            let lines = Fleet.Application.Secrets.lines("kit", judged, from: Self.origin, unrun: judged.unrun(read), names: [:], json: true)
            #expect(lines.count == 4)
            #expect(lines.first?.contains(#""proven":true"#) == true)
            #expect(lines.last?.contains(#""only":"reading""#) == true)
        }

        @Test func `a run without the reading compares no step with it and says so in JSON`() throws {
            let run = try Run(Self.log(Self.marked, Self.error("UninitCondition", Self.stack([Self.kit(20), Self.test(1)]), origin: Self.marking)))
            let lines = Fleet.Application.Secrets.lines("kit", run, from: Self.origin, unrun: nil, names: [:], json: false)
            #expect(lines.contains("    branch Sources/Kit/Kit.swift:20 in $s3Kit; marked at Sources/Kit/Kit.swift:10"))
            let json = Fleet.Application.Secrets.lines("kit", run, from: Self.origin, unrun: nil, names: [:], json: true)
            #expect(json.first?.contains(#""compared":false"#) == true)
        }

        @Test func `the steps only the reading names are listed in order, and in JSON with the marks of which nothing was seen`() throws {
            let run = try Run(Self.log(Self.marked))
            let unrun = run.unrun([Self.entry(.branch, 30), Self.entry(.address, 40)])
            #expect(unrun == [Self.entry(.address, 40), Self.entry(.branch, 30)])
            let lines = Fleet.Application.Secrets.lines("kit", run, from: Self.origin, unrun: unrun, names: [:], json: false)
            #expect(lines.contains("    only the reading: address Sources/Kit/Kit.swift:40 in Kit"))
            let json = Fleet.Application.Secrets.lines("kit", run, from: Self.origin, unrun: unrun, names: [:], json: true)
            #expect(json.contains(#"{"kind":"unseen","line":"Sources/Kit/Kit.swift:10"}"#), "\(json)")
        }

        @Test func `a log that does not end and one with too many reports are said to be so`() throws {
            #expect(throws: Fleet::Fleet.Error.self) { try Run(Self.marked) }
            var run = try Run(Self.log(Self.marked))
            run.errors = Run.detailed + 1
            #expect(Fleet.Application.Secrets.lines("kit", run, from: Self.origin, unrun: [], names: [:], json: false).last?.contains("--filter") == true)
        }

        @Test func `what the reading finds in the objects of a test target is left out`() {
            #expect(Fleet.Application.Secrets.isTest(".build/out/Intermediates.noindex/kit.build/Release-linux-x86_64/Kit Tests-p.build/Objects-normal/x86_64/a.o"))
            #expect(!Fleet.Application.Secrets.isTest(".build/out/Intermediates.noindex/kit.build/Release-linux-x86_64/Kit.build/Objects-normal/x86_64/a.o"))
        }

        @Test func `secrets takes --run, --unread and --filter`() throws {
            let command = try Command.parse(Fleet.Application.Secrets.self, from: ["--run", "--unread", "--filter", "Kit"], initial: .init())
            #expect(command.run)
            #expect(command.unread)
            #expect(command.filter == "Kit")
        }
    }
#endif
