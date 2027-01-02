#if Command
    import Fleet

    extension Fleet.Application.Secrets {
        struct Run: Swift.Equatable {
            var marks: Swift.Set<Swift.String> = []
            var seen: Swift.Set<Swift.String> = []
            var releases: Swift.Set<Swift.String> = []
            var steps: Swift.Set<Step> = []
            var runtime: Swift.Set<Swift.String> = []
            var destroys: Swift.Set<Swift.String> = []
            var elsewhere = 0
            var errors = 0
        }
    }

    extension Fleet.Application.Secrets.Run {
        init(_ log: Swift.String) throws(Fleet::Fleet.Error) {
            guard log.contains("<state>FINISHED</state>") else { throw .process("valgrind stopped before the program ended") }
            self.init()
            for error in log.split(separator: "<error>", omittingEmptySubsequences: false).dropFirst() {
                add(Report(error.split(separator: "</error>", maxSplits: 1, omittingEmptySubsequences: false).first ?? error))
            }
        }

        mutating func add(_ other: Self) {
            marks.formUnion(other.marks)
            seen.formUnion(other.seen)
            releases.formUnion(other.releases)
            steps.formUnion(other.steps)
            runtime.formUnion(other.runtime)
            destroys.formUnion(other.destroys)
            elsewhere += other.elsewhere
            errors = Swift.max(errors, other.errors)
        }

        private mutating func add(_ report: Report) {
            guard !report.isLeak else { return }
            errors += 1
            let place = Report.place(report.kind == "ClientCheck" ? Report.callers(report.stack) : report.stack)
            if report.isRuntime {
                runtime.insert(place?.line ?? "no line of the build")
                return
            }
            if report.isDestroy {
                destroys.insert(place?.line ?? "no line of the build")
                return
            }
            let mark = report.isSecret ? Report.place(Report.callers(report.origin)) : nil
            if report.isMark {
                if let place { marks.insert(place.line) }
                return
            }
            if let mark { seen.insert(mark.line) }
            guard let place else {
                elsewhere += 1
                return
            }
            if report.kind == "ClientCheck" {
                releases.insert(place.line)
                return
            }
            let kind = Step.kind(report.kind, isSecret: report.isSecret)
            let call = Report.caller(report.stack)
            let marking = Report.caller(report.origin)
            steps.insert(
                Step(
                    kind: kind,
                    line: place.line,
                    function: place.function,
                    what: kind == .unknown ? report.what : "",
                    mark: mark?.line,
                    earlier: report.isSecret && call != marking ? marking : nil
                )
            )
        }

        var unseen: [Swift.String] { marks.subtracting(seen).sorted() }

        var isProven: Swift.Bool { !marks.isDisjoint(with: seen) }

        var isClean: Swift.Bool { isProven && steps.allSatisfy { $0.kind == .trap } }

        static let detailed = 100

        func judged(_ read: [Fleet.Application.Secrets.Entry]) -> Self {
            let read = Swift.Dictionary(grouping: read, by: \.line).mapValues { Swift.Set($0.map(\.kind)) }
            var judged = self
            judged.steps = Swift.Set(
                steps.map { step in
                    let kinds = read[step.line] ?? []
                    var step = step
                    step.isRead = kinds.contains(step.kind)
                    if step.kind == .branch, !step.isRead, kinds.contains(.trap) {
                        step.kind = .trap
                        step.isRead = true
                    }
                    return step
                }
            )
            return judged
        }

        func unrun(_ read: [Fleet.Application.Secrets.Entry]) -> [Fleet.Application.Secrets.Entry] {
            let ran = Swift.Set(steps.map { [$0.kind.rawValue, $0.line] })
            return Swift.Set(read).filter { $0.kind != .release && !ran.contains([$0.kind.rawValue, $0.line]) }
                .sorted { ($0.kind.rawValue, $0.line, $0.function, $0.what) < ($1.kind.rawValue, $1.line, $1.function, $1.what) }
        }
    }
#endif
