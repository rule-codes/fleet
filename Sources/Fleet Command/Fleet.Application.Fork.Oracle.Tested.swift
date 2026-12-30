#if Command
    import File_System
    import Process
    import Product_Macro
    import Fleet
    import Fleet_Composition
    import Fleet_Fork
    import Fleet_Sweep

    extension Fleet.Application.Fork.Oracle {
        @Memberwise
        struct Tested: Sendable {
            let whole: Whole
            let listing: Fleet::Fleet.Fork.Oracle.Listing
            var apart: Fleet::Fleet.Fork.Oracle.Apart
            var alone: Fleet::Fleet.Fork.Oracle.Listing
            var unmeasured: Fleet::Fleet.Fork.Oracle.Listing = .init(tests: [])
            var texts: [Swift.String]
        }
    }

    extension Fleet.Application.Fork.Oracle.Tested {
        var reports: [Swift.String] { whole.reports + apart.reports }

        var unpassed: [Fleet::Fleet.Sweep.XUnit.Failure] { Fleet::Fleet.Sweep.XUnit.failures(in: reports) + apart.ended }

        var failures: [Fleet::Fleet.Sweep.XUnit.Failure] { unmeasured.unfailed(alone.unfailed(unpassed)) }

        var measured: Fleet::Fleet.Fork.Oracle.Listing { alone.failed(unpassed.filter { Fleet::Fleet.Fork.Oracle.isNamed($0, in: whole.spread) }) }

        var gaps: [Fleet::Fleet.Fork.Oracle.Gap] {
            guard case .exited = whole.status else { return [] }
            return apart.gaps(trap: Self.trap(in: whole.text, whole.status))
        }

        init(in directory: File.Directory, report: Swift.String, logs: Swift.String, silence: Swift.Int) async throws(Fleet::Fleet.Error) {
            try Fleet.Application.Fork.Oracle.lay(fixtures: "\(directory.path)")
            let listed = try await Fleet.Application.Compose().swift(
                ["test", "list", "--skip-build"],
                in: directory,
                log: "\(logs)test-list.log",
                timeout: .seconds(600)
            )
            guard case .exited(code: 0) = listed.status else {
                throw .process("swift test list ended \(listed.status); see \(logs)test-list.log")
            }
            let listing = Fleet::Fleet.Fork.Oracle.Listing(output: listed.text)
            let whole = try await Fleet.Application.Fork.Oracle.Whole(in: directory, report: report, log: "\(logs)test.log", silence: silence)
            self.init(
                whole: whole,
                listing: listing,
                apart: .init(missing: listing.missing(in: whole.reports)),
                alone: .init(tests: []),
                texts: [whole.text]
            )
            guard case .exited = whole.status else { return }
            try await runApart(in: directory, logs: logs, silence: silence)
            try await runAlone(in: directory, logs: logs, silence: silence)
        }

        static func extended(
            _ listing: Fleet::Fleet.Fork.Oracle.Listing,
            of targets: [Swift.String],
            beside others: [Swift.String],
            in package: Swift.String,
            logs: Swift.String
        ) async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Fork.Oracle.Listing {
            var tests: [Swift.String] = []
            guard !listing.outside(targets + others).tests.isEmpty else { return .init(tests: tests) }
            let directory = File.Directory(try Fleet.Application.Compose.path(package))
            for target in targets {
                let listed = try await Fleet.Application.Compose().swift(
                    ["test", "list", "--skip-build", "--test-product", target],
                    in: directory,
                    log: "\(logs)/test-list-\(target).log",
                    timeout: .seconds(600)
                )
                guard case .exited(code: 0) = listed.status else {
                    print("the tests of \(target) are counted by the module their names begin with: swift test list ended \(listed.status)")
                    continue
                }
                tests += Fleet::Fleet.Fork.Oracle.Listing(output: listed.text).outside(targets).tests
            }
            return .init(tests: tests)
        }

        private mutating func runApart(in directory: File.Directory, logs: Swift.String, silence: Swift.Int) async throws(Fleet::Fleet.Error) {
            var number = 0
            while let part = apart.next {
                number += 1
                print("\(part.tests.count) tests without a result run apart")
                let run = try await Self.run(part, in: directory, named: "\(logs)apart-\(number)", silence: silence)
                var trap: Swift.String? = Self.trap(in: run.text, run.status)
                if case .exited(code: 0) = run.status { trap = nil }
                apart.take(reports: run.reports, trap: trap)
                texts.append(run.text)
            }
        }

        private mutating func runAlone(in directory: File.Directory, logs: Swift.String, silence: Swift.Int) async throws(Fleet::Fleet.Error) {
            let suspects = listing.failed(unpassed).tests.filter { !apart.ends($0) }
            guard suspects.count <= 50 else { return }
            for (number, test) in suspects.enumerated() {
                let single = Fleet::Fleet.Fork.Oracle.Listing(tests: [test])
                let isSpread = single.failures(message: "").contains { Fleet::Fleet.Fork.Oracle.isNamed($0, in: whole.spread) }
                var spreads = 0
                for attempt in Fleet::Fleet.Fork.Oracle.Load.tries where attempt == 1 || isSpread {
                    let run = try await Self.run(single, in: directory, named: "\(logs)alone-\(number + 1)-\(attempt)", silence: silence)
                    texts.append(run.text)
                    if case .exited(let code) = run.status, code != 0, Fleet::Fleet.Composition.Log.passed(exit: code, run.text),
                        single.failures(message: "").contains(where: { Fleet::Fleet.Fork.Oracle.isNamed($0, in: run.spread) })
                    {
                        spreads += 1
                    }
                    guard case .exited(code: 0) = run.status else { continue }
                    let passed = single.passed(in: run.reports).tests
                    alone.tests += passed
                    if !passed.isEmpty { break }
                }
                if spreads == Fleet::Fleet.Fork.Oracle.Load.tries.count { unmeasured.tests.append(test) }
            }
        }

        private static func run(
            _ tests: Fleet::Fleet.Fork.Oracle.Listing,
            in directory: File.Directory,
            named name: Swift.String,
            silence: Swift.Int
        ) async throws(Fleet::Fleet.Error) -> Fleet.Application.Fork.Oracle.Whole {
            try await .init(
                in: directory,
                report: name,
                log: "\(name).log",
                filters: tests.filters,
                silence: silence,
                timeout: 600
            )
        }

        static func trap(in text: Swift.String, _ status: Process.Status) -> Swift.String {
            Fleet::Fleet.Sweep.Reason(log: text).trap ?? "swift test ended \(status)"
        }
    }
#endif
