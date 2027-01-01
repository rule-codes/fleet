#if Command && os(Linux)
    import Source
    import Source_Swift
    import Fleet
    import Fleet_Counted
    import Benchmark
    import Benchmark_Suite
    import Standard_Library_Extensions
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite
    struct `Fleet.Application.Allocations+room Tests` {
        static func program(room: Swift.String) -> Swift.String {
            """
            import Glibc

            nonisolated(unsafe) var allocations = 0
            nonisolated(unsafe) var isCounting = false

            @_silgen_name("__libc_malloc")
            func libraryMalloc(_ size: Int) -> UnsafeMutableRawPointer?

            @_cdecl("malloc")
            public func countedMalloc(_ size: Int) -> UnsafeMutableRawPointer? {
                if isCounting { allocations += 1 }
                return libraryMalloc(size)
            }

            enum Allocations {
            \(room)
            }

            @inline(never) func touch(_ room: inout InlineArray<16384, Int>) async { room[16383] &+= room[0] }

            @inline(never) func sent() async -> Int { 1 }

            @inline(never) func forwarded() async -> Int {
                var room = InlineArray<16384, Int>(repeating: 1)
                await touch(&room)
                let sent = await sent()
                return sent &+ room[16383]
            }

            func counted(deep: Bool) async -> Int {
                await Task.detached {
                    if deep { Allocations.deepen() }
                    allocations = 0
                    isCounting = true
                    let answer = await forwarded()
                    isCounting = false
                    precondition(answer == 3)
                    return allocations
                }.value
            }

            _ = await counted(deep: true)
            print(await counted(deep: false), await counted(deep: true))

            """
        }

        @Test(.hang)
        func `a forwarding call whose frames take more than 64 KiB takes no piece of the task's stack`() async throws {
            let suite = Benchmark.Suite(module: "Kit", imports: [], plan: Source::Source.Swift.plan([], vocabulary: .fleet))
            let start = try #require(suite.text.range(of: "        /// Takes and gives back"))
            let end = try #require(suite.text.range(of: "        /// Prints the counts of `call` at `size`"))
            let folder = "/tmp/rule-allocations-room-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
            try Fleet.Application.Allocations.create(folder)
            defer { Fleet.Application.Sweep.remove(folder) }
            try Fleet.Application.Compose.write(Self.program(room: Swift.String(suite.text[start.lowerBound..<end.lowerBound])), at: "\(folder)/main.swift")
            let built = try await Fleet.Application.Sweep.Lint.run([
                "swiftc", "-O", "\(folder)/main.swift", "-o", "\(folder)/room", "-Xlinker", "--export-dynamic-symbol=malloc",
            ])
            try #require(built.code == 0, "\(built.err)")
            let ran = try await Fleet.Application.Sweep.Lint.run(["\(folder)/room"])
            try #require(ran.code == 0, "\(ran.err)")
            let counts = ran.out.split(whereSeparator: \.isWhitespace).compactMap { Swift.Int($0) }
            try #require(counts.count == 2, "\(ran.out)")
            #expect(counts[0] > 0, "the frames fit the stack a task starts with, so the program holds nothing")
            #expect(counts[1] == 0)
        }
    }
#endif
