#if Command
    import Async_Fanout
    import Cardinal
    import Fleet
    import Fleet_Fanout

    extension Fleet.Application.Traps {
        static let share: Swift.UInt = 1_500_000

        static func jobs() async throws(Fleet::Fleet.Error) -> Cardinal {
            let read = try await Fleet.Application.Sweep.Lint.run(["cat", "/proc/meminfo"])
            guard read.code == 0 else { return Async.Fanout.processors }
            return jobs(free: free(meminfo: read.out), processors: Async.Fanout.processors)
        }

        static func free(meminfo: Swift.String) -> Swift.UInt? {
            let line = meminfo.split(separator: "\n").first { $0.hasPrefix("MemAvailable:") }
            return line?.split(separator: " ").dropFirst().first.flatMap { Swift.UInt($0) }
        }

        static func jobs(free: Swift.UInt?, processors: Cardinal) -> Cardinal {
            Swift::max(.one, Swift::min(processors, Cardinal((free ?? 0) / share)))
        }
    }
#endif
