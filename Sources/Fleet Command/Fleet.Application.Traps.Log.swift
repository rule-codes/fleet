#if Command
    import Fleet

    extension Fleet.Application.Traps {
        struct Log {
            var targets: [Target: [Target]] = [:]
            var calls: [Call] = []
        }
    }

    extension Fleet.Application.Traps.Log {
        static let target = "info: Target '"

        static let dependency = "info: ➜ "

        init(_ output: Swift.String) {
            self.init()
            var current: Target?
            var seen: Swift.Set<Swift.String> = []
            for line in output.split(separator: "\n") {
                if line.hasPrefix(Self.target) {
                    current = Target(quoted: line)
                    if let current { targets[current, default: []] += [] }
                } else if line.hasPrefix(Self.dependency) {
                    if let current, let lower = Target(quoted: line) { targets[current, default: []].append(lower) }
                } else if line.contains("builtin-SwiftDriver -- "), let invocation = Fleet.Application.Traps.Invocation.read(Swift.String(line)).first {
                    let target = invocation.list.flatMap(Target.init(list:))
                    if seen.insert(target?.spelled ?? invocation.module).inserted {
                        calls.append(.init(target: target, line: Swift.String(line), invocation: invocation))
                    }
                }
            }
        }

        var isWhole: Swift.Bool {
            !targets.isEmpty && calls.allSatisfy { call in call.target.map { targets[$0] != nil } ?? false }
        }

        func merged(onto kept: Self) -> Self {
            let targets = targets.isEmpty ? kept.targets : targets
            let written = Swift.Set(calls.map(\.target))
            let left = kept.calls.filter { call in !written.contains(call.target) && call.target.map { targets[$0] != nil } ?? false }
            return .init(targets: targets, calls: left + calls)
        }

        var invocations: [Fleet.Application.Traps.Invocation] {
            var seen: Swift.Set<Swift.String> = []
            return ordered.map(\.invocation).filter { seen.insert($0.module).inserted }
        }

        private var ordered: [Call] {
            guard isWhole else { return calls }
            var places: [Target: Swift.Int] = [:]
            var entered: Swift.Set<Target> = []
            for target in targets.keys.sorted(by: { $0.spelled < $1.spelled }) {
                var waiting = [(target: target, isLeft: false)]
                while let next = waiting.popLast() {
                    if next.isLeft {
                        places[next.target] = places.count
                    } else if entered.insert(next.target).inserted {
                        waiting.append((next.target, true))
                        waiting += (targets[next.target] ?? []).sorted { $0.spelled > $1.spelled }.map { ($0, false) }
                    }
                }
            }
            return calls.sorted { first, second in
                (first.target.flatMap { places[$0] } ?? 0) < (second.target.flatMap { places[$0] } ?? 0)
            }
        }

        var text: Swift.String {
            let graph = targets.sorted { $0.key.spelled < $1.key.spelled }.flatMap { target, lower in
                ["info: Target \(target.spelled)"] + lower.map { "\(Self.dependency)Explicit dependency on target \($0.spelled)" }
            }
            return (graph + calls.map(\.line)).joined(separator: "\n") + "\n"
        }
    }
#endif
