#if Command && !os(Windows)
    package import Clock_Concurrency
    import Fleet
    package import Synchronization

    import Fleet_Command

    extension Fleet.Application.Stage {
        package final class Still: Swift.Clock {
            package typealias Instant = Clock::Clock.Immediate.Instant

            package let now = Clock::Clock.Immediate().now
            package let minimumResolution = Swift.Duration.zero
            package let slept = Mutex<[Swift.Duration]>([])
            let isCancelled: Swift.Bool

            package init(isCancelled: Swift.Bool = false) { self.isCancelled = isCancelled }

            package func sleep(until deadline: Clock::Clock.Immediate.Instant, tolerance: Swift.Duration?) async throws {
                if isCancelled { throw CancellationError() }
                slept.withLock { $0.append(now.duration(to: deadline)) }
            }
        }
    }
#endif
