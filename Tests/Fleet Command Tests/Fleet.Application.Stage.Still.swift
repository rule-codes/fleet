#if Command && !os(Windows)
    import Clock_Concurrency
    import Fleet
    import Synchronization

    @testable import Fleet_Command

    extension Fleet.Application.Stage {
        final class Still: Swift.Clock {
            typealias Instant = Clock::Clock.Immediate.Instant

            let now = Clock::Clock.Immediate().now
            let minimumResolution = Swift.Duration.zero
            let slept = Mutex<[Swift.Duration]>([])
            let isCancelled: Swift.Bool

            init(isCancelled: Swift.Bool = false) { self.isCancelled = isCancelled }

            func sleep(until deadline: Instant, tolerance: Swift.Duration?) async throws {
                if isCancelled { throw CancellationError() }
                slept.withLock { $0.append(now.duration(to: deadline)) }
            }
        }
    }
#endif
