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
        struct Whole: Sendable {
            let status: Process.Status
            let text: Swift.String
            let reports: [Swift.String]
            var hang: Fleet::Fleet.Fork.Oracle.Hang? = nil
            var hung: [Swift.String]? = nil
        }
    }

    extension Fleet.Application.Fork.Oracle.Whole {
        var spread: Swift.Set<Swift.String> { Fleet::Fleet.Composition.Log.unmeasured(in: text) }

        init(
            in directory: File.Directory,
            report: Swift.String,
            log: Swift.String,
            filters: [Swift.String] = [],
            silence: Swift.Int,
            timeout: Swift.Int = 3600
        ) async throws(Fleet::Fleet.Error) {
            let first = try await Self.run(
                ["--parallel"] + filters,
                in: directory,
                report: report,
                log: log,
                silence: silence,
                timeout: timeout
            )
            guard filters.isEmpty, let testing = first.hang?.half else {
                self = first
                return
            }
            print("rule codes fork oracle: the Swift Testing half hung, so it runs once more one test at a time")
            let serial = try await Self.run(
                ["--disable-xctest", "--no-parallel"],
                in: directory,
                report: "\(report)-serial",
                log: "\(log)-serial",
                silence: silence,
                timeout: timeout
            )
            self.init(
                status: serial.status,
                text: first.text + serial.text,
                reports: first.reports + serial.reports,
                hang: serial.hang,
                hung: testing
            )
        }

        private static func run(
            _ arguments: [Swift.String],
            in directory: File.Directory,
            report: Swift.String,
            log: Swift.String,
            silence: Swift.Int,
            timeout: Swift.Int
        ) async throws(Fleet::Fleet.Error) -> Self {
            let events = "\(log).events"
            let running = Fleet.Application.Compose.running(of: log)
            for stale in ["\(report).xml", "\(report)-swift-testing.xml"] {
                Fleet.Application.Sweep.remove(stale)
            }
            let run = try await Fleet.Application.Compose().swift(
                ["test", "--skip-build", "--verbose", "--xunit-output", "\(report).xml", "--event-stream-version", "0", "--event-stream-output-path", events]
                    + arguments,
                in: directory,
                log: log,
                timeout: .seconds(timeout),
                silence: .seconds(silence),
                watching: events
            )
            let limit = run.text.split(separator: "\n").last { line in
                line.hasPrefix(Fleet.Application.Compose.silent) || line.hasPrefix(Fleet.Application.Compose.expired)
            }
            var hang: Fleet::Fleet.Fork.Oracle.Hang?
            if let limit {
                let found = Fleet::Fleet.Fork.Oracle.Hang(
                    limit: Swift.String(limit.dropFirst("rule: ".count)),
                    events: Self.written(events),
                    running: Self.written(running),
                    log: run.text
                )
                print("rule codes fork oracle: \(found.message)")
                hang = found
            }
            let reports = Self.reports(at: report, events: hang == nil ? events : "", log: run.text).filter { hang == nil || $0.contains("</testsuites>") }
            return .init(status: run.status, text: run.text, reports: reports, hang: hang)
        }

        private static func written(_ file: Swift.String) -> Swift.String { Fleet.Application.Fork.Surface.text(file) ?? "" }

        static func reports(at report: Swift.String, events: Swift.String, log: Swift.String) -> [Swift.String] {
            let text = Fleet.Application.Fork.Surface.text
            let xctest = text("\(report).xml").map { Fleet::Fleet.Sweep.XUnit.skipping(in: $0, log: log) }
            let testing = text(events).flatMap(Fleet::Fleet.Sweep.XUnit.report) ?? text("\(report)-swift-testing.xml")
            return [xctest, testing].compactMap { $0 }
        }
    }
#endif
