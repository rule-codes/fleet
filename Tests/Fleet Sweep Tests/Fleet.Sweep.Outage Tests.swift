#if Command
    import Fleet
    import Sweep
    import Testing

    @testable import Fleet_Sweep

    @Suite struct `Fleet.Sweep.Outage Tests` {
        @Test func `a full disk is the machine, a clone that failed is the network, a failing test is neither`() {
            #expect(Fleet.Sweep.Outage.kind(in: "error: No space left on device") == .machine)
            #expect(Fleet.Sweep.Outage.kind(in: "error: Failed to clone repository https://example.org/a") == .network)
            #expect(Fleet.Sweep.Outage.kind(in: "✘ Test a() failed after 0.1 seconds") == nil)
        }

        @Test func `a repository that asks for a login is refused, one that did not answer is not`() {
            let asked = "error: Failed to clone repository https://example.org/a:\n    fatal: could not read Username for 'https://example.org': terminal prompts disabled"
            #expect(Fleet.Sweep.Outage.refused(in: asked))
            #expect(!Fleet.Sweep.Outage.refused(in: "error: Failed to clone repository https://example.org/a:\n    fatal: unable to access: Connection reset"))
        }

        @Test func `a compiler that crashed is told from a compiler that found an error`() {
            #expect(Fleet.Sweep.Outage.crash(in: "x\nerror: compile command failed due to signal 6 (use -v to see invocation)\n") != nil)
            #expect(Fleet.Sweep.Outage.crash(in: "/w/a.swift:1:2: error: no such module 'B'") == nil)
        }

        @Test func `a crash of SwiftPM is known by the place it stopped in libdispatch, not by its signal`() {
            func dump(_ frame: Swift.String, program: Swift.String = "swift-build") -> Swift.String {
                """
                *** Signal 11: Backtracing from 0x7fd6bbd66960... done ***
                Thread 2 "DispatchWorker" crashed:

                0      0x00007fd6bbd66960 \(frame)
                1 [ra] 0x00007fd6bbd5c022 _dispatch_mgr_invoke + 129 in libdispatch.so

                Thread 0 "\(program)":

                0      0x00007fd6b9a455eb sigsuspend + 75 in libc.so.6
                """
            }
            let frame = "_dispatch_event_loop_drain + 1120 in libdispatch.so"
            #expect(Fleet.Sweep.Outage.isManagerCrash(dump(frame)))
            #expect(Fleet.Sweep.Outage.isManagerCrash(dump(frame).split(separator: "\n", omittingEmptySubsequences: false).map { "12\t\($0)" }.joined(separator: "\n")))
            #expect(!Fleet.Sweep.Outage.isManagerCrash(dump("abort + 12 in libc.so.6")))
            #expect(!Fleet.Sweep.Outage.isManagerCrash(dump(frame, program: "Kit Tests")))
            #expect(!Fleet.Sweep.Outage.isManagerCrash("rule codes traps: UNMEASURED: the build was killed by signal 11:"))
        }

        @Test func `a killed runner gives no verdict, so the step is not run`() {
            #expect(Fleet.Sweep.Outage.unjudged(step: "build", killed: true, error: "build ended with signal 9", log: "") == .memory)
        }

        @Test func `a failed download or resolve gives no verdict, so the step is not run`() {
            let download = "error: Failed to clone repository https://example.org/a"
            #expect(Fleet.Sweep.Outage.unjudged(step: "build", killed: false, error: download, log: download) == .network)
            #expect(Fleet.Sweep.Outage.unjudged(step: "resolve", killed: false, error: "error: no versions match", log: "error: no versions match") == .failed)
        }

        @Test func `a manifest that is refused, a compiler error and a failing test are verdicts`() {
            let manifest = "/w/a/Package.swift:3:1: error: cannot find 'Target' in scope"
            #expect(Fleet.Sweep.Outage.unjudged(step: "resolve", killed: false, error: manifest, log: manifest) == nil)
            #expect(Fleet.Sweep.Outage.unjudged(step: "build", killed: false, error: "/w/a.swift:1:2: error: no such module 'B'", log: "") == nil)
            #expect(Fleet.Sweep.Outage.unjudged(step: "test", killed: false, error: "✘ Connection reset by peer", log: "") == nil)
        }

        @Test func `only the attempts at the end count as in a row`() {
            let machine = Sweep.Attempt(kind: .machine, detail: "")
            let network = Sweep.Attempt(kind: .network, detail: "")
            let failed = Sweep.Attempt(kind: .failed, detail: "")
            #expect(Fleet.Sweep.Outage.trailing([machine, failed, network, machine]) == 2)
            #expect(Fleet.Sweep.Outage.trailing([machine, failed]) == 0)
        }
    }

    extension `Fleet.Sweep.Outage Tests` {
        @Test(arguments: ["error: unexpected signal code 9", "clang exited with signal 9", "terminated by signal SIGKILL"])
        func `a process the system killed is told by its signal`(log: Swift.String) {
            #expect(Fleet.Sweep.Outage.killed(in: log))
            #expect(!Fleet.Sweep.Outage.killed(in: "error: unexpected signal code 6"))
        }
    }
#endif
