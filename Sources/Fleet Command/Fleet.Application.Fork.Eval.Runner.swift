#if Command
    import Fleet
    import Fleet_Composition
    import Fleet_Fork
    internal import Package

    extension Fleet.Application.Fork.Eval {
        struct Runner: Sendable {
            let side: Swift.String
            let suites: [Fleet::Fleet.Fork.Eval.Suite]
            let programs: [Swift.String: Swift.String]
            let xctest: Swift.String
            let testing: Swift.String
            let frameworks: [Swift.String]

            init(package: Swift.String, side: Swift.String, _ counter: Counter) async throws(Fleet::Fleet.Error) {
                self.side = side
                let folder = try await Sides.products(of: package, counter)
                var programs: [Swift.String: Swift.String] = [:]
                #if os(macOS)
                    let suffix = ".xctest"
                    func found(_ name: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String {
                        Swift.String(try await counter.run(["xcrun"] + name.split(separator: " ").map(Swift.String.init)).prefix { !$0.isNewline })
                    }
                    let swift = try await found("-f swift")
                    xctest = try await found("-f xctest")
                    testing = "\(swift.dropLast("/bin/swift".count))/libexec/swift/pm/swiftpm-testing-helper"
                #else
                    let suffix = "-test-runner"
                    (xctest, testing) = ("", "")
                #endif
                frameworks = try await Fleet.Application.Fork.frameworks(until: counter.end)
                var suites: [Fleet::Fleet.Fork.Eval.Suite] = []
                for entry in Fleet.Application.Fork.Surface.entries(of: folder).sorted() where entry.hasSuffix(suffix) {
                    let product = Swift.String(entry.dropLast(suffix.count))
                    let runner = Package::Package.Module(of: product).name
                    programs[runner] = "\(folder)/\(entry)"
                    let listed = try await counter.run(["swift", "test", "list", "--skip-build", "-c", "release", "--test-product", product], in: package)
                    suites += Fleet::Fleet.Fork.Eval.Suite.all(listed: listed, runner: runner)
                }
                self.programs = programs
                self.suites = suites
            }
        }
    }

    extension Fleet.Application.Fork.Eval.Runner {
        typealias Suite = Fleet::Fleet.Fork.Eval.Suite
        typealias Counter = Fleet.Application.Fork.Eval.Counter
        typealias Outcome = Fleet.Application.Fork.Eval.Found.Outcome

        static let nothing = "RuleForkEvalNothing"

        func count(_ suite: Suite, less floor: Fleet::Fleet.Fork.Eval.Amounts?, _ counter: Counter) async -> Outcome {
            guard let floor else { return .failure(.process("a run of no test left no counts")) }
            do throws(Fleet::Fleet.Error) {
                let counted = try await counter.count(try Self.program(of: suite, in: programs, xctest: xctest, testing: testing), as: "\(side) \(suite.name)", variables: frameworks)
                return .success(counted.less(floor))
            } catch {
                return .failure(error)
            }
        }

        static func none(of suite: Suite) -> Suite {
            let name =
                switch suite.library {
                case .xctest: "\(suite.name)/\(nothing)"
                case .testing: "\(suite.runner).\(nothing)"
                }
            return .init(name: name, library: suite.library, runner: suite.runner)
        }

        func floor(of suite: Suite, _ counter: Counter) async -> Fleet::Fleet.Fork.Eval.Amounts? {
            let none = Self.none(of: suite)
            do throws(Fleet::Fleet.Error) {
                return try await counter.count(
                    try Self.program(of: none, in: programs, xctest: xctest, testing: testing),
                    as: "\(side) nothing \(suite.runner) \(suite.library.rawValue)",
                    ending: false,
                    variables: frameworks
                )
            } catch {
                return nil
            }
        }

        static func program(
            of suite: Suite,
            in programs: [Swift.String: Swift.String],
            xctest: Swift.String = "",
            testing: Swift.String = ""
        ) throws(Fleet::Fleet.Error) -> [Swift.String] {
            guard let built = programs[suite.runner] else { throw .process("no built tests of \(suite.runner)") }
            #if os(macOS)
                let name = Swift.String((built.split(separator: "/").last ?? "").dropLast(".xctest".count))
                switch suite.library {
                case .xctest: return [xctest, "-XCTest", suite.name, built]

                case .testing:
                    let binary = "\(built)/Contents/MacOS/\(name)"
                    return [testing, "--test-bundle-path", binary, "--filter", suite.pattern, binary, "--testing-library", suite.library.rawValue]
                }
            #else
                switch suite.library {
                case .xctest: return [built, suite.name]
                case .testing: return [built, "--testing-library", suite.library.rawValue, "--filter", suite.pattern]
                }
            #endif
        }
    }
#endif
