#if Command
    import Cardinal
    import Text
    import Fleet
    import Fleet_Coverage
    import Path
    import Test
    import Test_Coverage
    import Testing

    @Suite
    struct `Fleet.Coverage.State Tests` {
        static func function(
            _ mangled: Swift.String,
            target: Swift.String = "Kit",
            file: Path::Path = "Sources/Kit/Kit.swift",
            count: Cardinal
        ) -> Test::Test.Coverage.Function {
            .init(target: target, mangled: mangled, file: file, line: 1, count: count)
        }

        @Test
        func `the state is red when a function never ran, green when all did, empty with nothing declared`() throws {
            let functions = [Self.function("$sUsed", count: 3), Self.function("$sUnused", count: 0)]
            #expect(Fleet.Coverage.State(functions: functions, declared: 2) == .red)
            #expect(Fleet.Coverage.State(functions: functions.filter { $0.count > 0 }, declared: 2) == .green)
            #expect(Fleet.Coverage.State(functions: [], declared: 0) == .empty)
            #expect(Fleet.Coverage.State(functions: nil, declared: 0) == .empty)
            #expect(Fleet.Coverage.State(functions: nil, declared: 3) == .red)
        }

        @Test
        func `a package that declares functions and has none measured is not green`() {
            #expect(Fleet.Coverage.State(functions: [], declared: 3) != .green)
            #expect(Fleet.Coverage.State(functions: [], declared: ["Kit": 3]) != .green)
        }

        @Test
        func `a library whose one function is under a trait does not read green`() {
            let functions = [Self.function("$s5Other4usedSiyF", target: "Other", count: 2)]
            #expect(Fleet.Coverage.State(functions: functions, declared: ["Kit": 1, "Other": 1]) == .red)
            #expect(Fleet.Coverage.State(functions: functions, declared: ["Kit": 0, "Other": 1]) == .green)
            let built = functions + [Self.function("$s3Kit6linkedSiyF", count: 0)]
            #expect(Fleet.Coverage.State(functions: built, declared: ["Kit": 1, "Other": 1]) == .red)
        }

        @Test
        func `a fixture whose dependency does not compile reads notbuilt`() {
            let output = """
                Building for debugging...
                /p/.build/checkouts/broken/Sources/Broken/Broken.swift:3:9: error: cannot find 'missing' in scope
                /elsewhere/local/Sources/Local/Local.swift:1:1: \u{1B}[1;31merror: \u{1B}[1;39mexpected declaration\u{1B}[0;0m
                /p/Sources/Kit/Kit.swift:4:2: error: no such module 'Broken'
                error: fatalError
                """
            let broken = Fleet.Coverage.State.broken(output, root: "/p")
            #expect(broken == ["broken", "local"])
            #expect(Fleet.Coverage.State(functions: nil, declared: ["Kit": 1], broken: broken) == .notbuilt)
            #expect(Fleet.Coverage.State.broken("/p/Sources/Kit/Kit.swift:4:2: error: x", root: "/p").isEmpty)
            #expect(Fleet.Coverage.State(functions: nil, declared: ["Kit": 1]) == .red)
            #expect(Fleet.Coverage.State.broken("ld: error: /p", root: "/p").isEmpty)
            #expect(Fleet.Coverage.State.broken("ld.lld: error: no file", root: "/p/").isEmpty)
            #expect(Fleet.Coverage.State.broken("/p/Sources/Kit/Kit.swift:4:2: error: x", root: "/p/").isEmpty)
            #expect(Fleet.Coverage.State.broken("/q/.build/checkouts/:4:2: error: x", root: "/p").isEmpty)
            #expect(Fleet.Coverage.State(functions: nil, declared: ["Kit": 0]) == .empty)
            #expect(Fleet.Coverage.State(functions: [], declared: ["Kit": 0]) == .empty)
            #expect(Fleet.Coverage.State(functions: nil, declared: ["Kit": .max, "Other": 1]) == .red)
        }

        @Test
        func `a function no test can record does not turn the state red, and another one does`() {
            var dying = Self.function("$sDie", count: 0)
            dying.exception = .returnsNever
            let unrun = Self.function("$sUnrun", count: 0)
            #expect(Fleet.Coverage.State(functions: [dying], declared: ["Kit": 1]) == .green)
            #expect(Fleet.Coverage.State(functions: [dying, unrun], declared: ["Kit": 1]) == .red)
        }

        @Test
        func `a function under a folder named Generated is not judged`() {
            let functions = [Self.function("$sZones", file: "Sources/Kit/Generated/Zones.swift", count: 0), Self.function("$sUsed", count: 1)]
            #expect(functions.map { Fleet.Coverage.isGenerated($0.file) } == [true, false])
            #expect(Fleet.Coverage.State(functions: functions.filter { !Fleet.Coverage.isGenerated($0.file) }, declared: ["Kit": 1]) == .green)
            #expect(!Fleet.Coverage.isGenerated("Sources/Kit/Generated"))
        }

        @Test
        func `every state has a word of its own`() {
            #expect(([.green, .red, .empty, .notbuilt] as [Fleet.Coverage.State]).map(\.spelled) == ["green", "red", "empty", "notbuilt"])
        }
    }
#endif
