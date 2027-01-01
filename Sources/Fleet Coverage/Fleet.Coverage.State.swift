#if Command
    import ECMA_48
    internal import Fleet
    package import Test
    package import Test_Coverage

    extension Fleet.Coverage {
        package enum State: Sendable, Hashable {
            case green
            case red
            case empty
            case notbuilt
        }
    }

    extension Fleet.Coverage.State {
        package init(functions: [Test::Test.Coverage.Function]?, declared: Swift.Int) {
            guard let functions else {
                self = declared == 0 ? .empty : .red
                return
            }
            if functions.isEmpty {
                self = declared == 0 ? .empty : .red
            } else {
                self = functions.contains { $0.count == 0 && $0.exception == nil } ? .red : .green
            }
        }

        package init(functions: [Test::Test.Coverage.Function]?, declared: [Swift.String: Swift.Int], broken: [Swift.String] = []) {
            let isBare = declared.values.allSatisfy { $0 == 0 }
            guard let functions else {
                self = !broken.isEmpty ? .notbuilt : isBare ? .empty : .red
                return
            }
            let measured = Swift.Set(functions.map(\.target))
            if declared.contains(where: { $0.value > 0 && !measured.contains($0.key) }) {
                self = .red
                return
            }
            self = .init(functions: functions, declared: isBare ? 0 : 1)
        }

        package static func broken(_ output: Swift.String, root: Swift.String) -> [Swift.String] {
            let rootPrefix = root.hasSuffix("/") ? root : root + "/"
            var found: Swift.Set<Swift.String> = []
            for line in ECMA.`48`.Control.stripping(output).split(separator: "\n") where line.contains(": error:") {
                guard let start = line.firstIndex(of: "/") else { continue }
                let path = line[start...].prefix { $0 != ":" }
                if let range = path.firstRange(of: "/checkouts/") {
                    let name = path[range.upperBound...].prefix { $0 != "/" }
                    if !name.isEmpty { found.insert(Swift.String(name)) }
                    continue
                }
                guard !path.hasPrefix(rootPrefix), let sources = path.firstRange(of: "/Sources/") else { continue }
                if let name = path[..<sources.lowerBound].split(separator: "/").last { found.insert(Swift.String(name)) }
            }
            return found.sorted()
        }

        package var spelled: Swift.String {
            switch self {
            case .green: "green"
            case .red: "red"
            case .empty: "empty"
            case .notbuilt: "notbuilt"
            }
        }
    }
#endif
