#if Command
    import Process
    import Fleet
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.again Tests` {
        static let crash = """
            Thread 2 "DispatchWorker" crashed:

            0      0x00007fd6bbd66960 _dispatch_event_loop_drain + 1120 in libdispatch.so

            Thread 0 "swift-build":
            """

        static func runs(_ status: Process.Status, _ said: Swift.String, crashing: Swift.Int) -> Swift.Int {
            var count = 0
            _ = Fleet.Application.again {
                count += 1
                return count
            } ended: { run in
                run <= crashing ? (status, said) : (.exited(code: 0), "")
            }
            return count
        }

        @Test func `a command SwiftPM crashed in is started again, at most four times in all`() {
            #expect(Self.runs(.signaled(signal: 11), Self.crash, crashing: 1) == 2)
            #expect(Self.runs(.exited(code: 139), Self.crash, crashing: 2) == 3)
            #expect(Self.runs(.signaled(signal: 11), Self.crash, crashing: 9) == 4)
        }

        @Test func `any other end is the answer of the first run`() {
            #expect(Self.runs(.signaled(signal: 11), "no dump", crashing: 9) == 1)
            #expect(Self.runs(.exited(code: 1), Self.crash, crashing: 9) == 1)
            #expect(Self.runs(.signaled(signal: 9), Self.crash, crashing: 9) == 1)
        }
    }
#endif
