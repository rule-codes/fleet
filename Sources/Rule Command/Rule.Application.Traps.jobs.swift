#if Command
    import Async_Fanout
    import Cardinal
    import File_System
    import Rule

    extension Rule.Application.Traps {
        static let share: Swift.UInt = 1_500_000

        static func jobs() throws(Rule::Rule.Error) -> Cardinal {
            let file = try Rule.Application.Compose.path("/proc/meminfo")
            guard File.System.Stat.exists(at: file) else { return Async.Fanout.processors }
            return jobs(meminfo: try Rule.Application.Rename.text(at: file), processors: Async.Fanout.processors)
        }

        static func jobs(meminfo: Swift.String, processors: Cardinal) -> Cardinal {
            let line = meminfo.split(separator: "\n").first { $0.hasPrefix("MemAvailable:") }
            guard let free = line?.split(separator: " ").dropFirst().first.flatMap({ Swift.UInt($0) }) else { return .one }
            return Swift::max(.one, Swift::min(processors, Cardinal(free / share)))
        }
    }
#endif
