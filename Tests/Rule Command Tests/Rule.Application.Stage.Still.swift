#if Command && !os(Windows)
    import Rule
    import Synchronization

    @testable import Rule_Command

    extension Rule.Application.Stage {
        final class Still: Swift.Clock {
            typealias Instant = Swift.ContinuousClock.Instant

            let now = Swift.ContinuousClock.now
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
