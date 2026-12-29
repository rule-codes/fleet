#if Command
    package import Fleet
    internal import Standard_Library_Extensions

    extension Fleet.Counted {
        package struct Suite: Sendable, Hashable {

            package let text: Swift.String
            package let module: Swift.String
            package let owners: [Swift.Int: Swift.String]

            package init(
                module: Swift.String,
                imports: [Swift.String],
                guarded: [Swift.String] = [],
                plan: Fleet.Counted.Plan,
                shadowed: [Swift.String] = [],
                selected: [Swift.String] = [],
                limit: Swift.Int = Self.limit
            ) {
                let nested = Self.nested(in: plan)
                func written(_ expression: Swift.String) -> Swift.String {
                    Self.aliased(Self.selecting(selected, of: module, in: expression), nested)
                }
                var lines: [Swift.String] = []
                var owners: [Swift.Int: Swift.String] = [:]
                func line(_ text: Swift.String, owner: Swift.String? = nil) {
                    for part in text.split(separator: "\n", omittingEmptySubsequences: false) {
                        lines.append(Swift.String(part))
                        if let owner { owners[lines.count] = owner }
                    }
                }
                line("#if (os(macOS) || os(Linux)) && !DEBUG")
                for text in Self.imports(of: imports + ["Benchmark", "Counted_Callgrind", "Dispatch", module, "Testing"], guarded: guarded) { line(text) }
                line("")
                line("    #if os(macOS)")
                line("        import Apple_Darwin")
                line("        import Apple_Darwin_Memory")
                line("        import Darwin")
                line("    #else")
                line("        import Glibc")
                line("        import Linux_Kernel")
                line("        import Linux_Kernel_Memory_Standard")
                line("    #endif")
                line("")
                line("    /// What `ExecutorJob.kind` answers for a job, 0 for a task. The property is SPI, and an Apple SDK ships")
                line("    /// no interface for SPI, so it is bound by its symbol.")
                line("    @_silgen_name(\"$ss11ExecutorJobV4kindAB4KindVvg\")")
                line("    private func kind(of job: UnownedJob) -> Swift.UInt8")
                line("")
                if Self.isEmptySequenceUsed(by: plan) {
                    line("    /// An empty sequence whose iterator allocates nothing, where one of the standard library's makes allocations of its own.")
                    line("    private struct \(Fleet.Counted.Standard.empty)<Element, Failure: Swift.Error>: Swift.AsyncSequence, Swift.Sendable {")
                    line("        struct AsyncIterator: Swift.AsyncIteratorProtocol {")
                    line("            mutating func next(isolation actor: isolated (any Actor)?) async throws(Failure) -> Element? { nil }")
                    line("        }")
                    line("")
                    line("        func makeAsyncIterator() -> AsyncIterator { AsyncIterator() }")
                    line("    }")
                    line("")
                }
                line("    /// Ends the process when a test takes longer than its counted calls may, wherever in the test it waits, and")
                line("    /// notes the name of each test before it runs in the file the environment names, which a killed run leaves.")
                line("    private struct Watched: Testing::SuiteTrait, Testing::TestTrait, Testing::TestScoping {")
                line("        var isRecursive: Swift.Bool { true }")
                line("")
                line("        @concurrent")
                line("        func provideScope(")
                line("            for test: Testing::Test,")
                line("            testCase: Testing::Test.Case?,")
                line("            performing function: @concurrent @Sendable () async throws -> Swift.Void")
                line("        ) async throws {")
                line("            let name = test.displayName ?? test.name")
                line("            if let path = unsafe getenv(\"\(Self.progress)\"), let file = unsafe fopen(path, \"a\") {")
                line("                _ = unsafe fputs(name + \"\\n\", file)")
                line("                _ = unsafe fclose(file)")
                line("            }")
                line("            let watch = DispatchWorkItem {")
                line("                Swift.print(\"\(Self.Marker.stuck)\\t\\(name)\\t\(Self.patience(limit))\\t\(module)\")")
                line("                _ = fflush(nil)")
                line("                _exit(1)")
                line("            }")
                line("            DispatchQueue.global().asyncAfter(deadline: .now() + .seconds(\(Self.patience(limit))), execute: watch)")
                line("            defer { watch.cancel() }")
                line("            try await function()")
                line("        }")
                line("    }")
                line("")
                line("    /// The allocation calls of each public call, counted on every thread of the process while the call runs,")
                line("    /// past those of an empty body. A call is counted once, and that count dropped, so what a process makes")
                line("    /// once (a value, the metadata of a generic type) is not in it. It is then counted several times, and the run")
                line("    /// of the suite repeated, and the least kept, as a call that starts tasks allocates a different number from")
                line("    /// run to run. The counts hold for optimized code, so the suite runs in a release build")
                line("    /// (`swift test -c release`) only.")
                line("    /// Generated by `rule codes allocations --count`; each test prints its count for census. Hand-written")
                line("    /// counted calls under the package's Tests/Allocations/<target> are compiled into this target and call")
                line("    /// `Self.record(_:expected:_:)`, with a synchronous or an async body, in an extension of this struct.")
                line("    @Suite(.serialized, Watched())")
                line("    struct \(Self.name) {")
                for name in shadowed { line("        private typealias \(name) = \(Self.alias(of: name))") }
                for (index, name) in nested.enumerated() { line("        private typealias \(Self.nested(index)) = \(name)") }
                line("        /// The seconds a counted call may take before the process prints it as timed out and ends.")
                line("        static let secondsPerCall = \(limit)")
                line("")
                line("        /// The counts of a call the least is taken of, fewer once they have taken `secondsOfSamples`.")
                line("        static let samples = \(Self.samples)")
                line("")
                line("        static let secondsOfSamples = 1")
                line("")
                line("        /// The allocation calls `body` makes past those of `idle`, as `amounts(_:_:idle:)` measures them.")
                line("        static func calls(_ call: Swift.String, _ body: () -> Swift.Void, idle: () -> Swift.Void = {}, besides: () -> Swift.UInt = { 0 }) -> Swift.UInt {")
                line("            Self.amounts(call, body, idle: idle, besides: besides).calls")
                line("        }")
                line("")
                line("        /// The least count of `body` past that of `idle`, less the calls `besides` answers for each run of")
                line("        /// `body`. A watch armed outside the counted region ends the process when `call` takes longer than")
                line("        /// `secondsPerCall`, as a call that blocks until another thread stops it would.")
                line("        static func amounts(_ call: Swift.String, _ body: () -> Swift.Void, idle: () -> Swift.Void = {}, besides: () -> Swift.UInt = { 0 }) -> Amounts {")
                line("            _ = Self.firstThrow")
                line("            let watch = DispatchWorkItem { Self.timedOut(call) }")
                line("            DispatchQueue.global().asyncAfter(deadline: .now() + .seconds(Self.secondsPerCall), execute: watch)")
                line("            defer { watch.cancel() }")
                line("            guard !Self.isExecuting else {")
                line("                body()")
                line("                Self.execute(body)")
                line("                return (calls: 0, bytes: 0)")
                line("            }")
                line("            _ = Self.count(idle)")
                line("            _ = Self.count(body)")
                line("            var idles: [Amounts] = []")
                line("            var bodies: [Amounts] = []")
                line("            idles.reserveCapacity(Self.samples)")
                line("            bodies.reserveCapacity(Self.samples)")
                line("            let end = DispatchTime.now() + .seconds(Self.secondsOfSamples)")
                line("            repeat {")
                line("                idles.append(Self.count(idle))")
                line("                let run = Self.count(body)")
                line("                let other = besides()")
                line("                bodies.append((calls: run.calls > other ? run.calls - other : 0, bytes: run.bytes))")
                line("            } while bodies.count < Self.samples && DispatchTime.now() < end")
                line("            let empty = Self.least(idles)")
                line("            let counted = Self.least(bodies)")
                line("            return (")
                line("                calls: counted.calls > empty.calls ? counted.calls - empty.calls : 0,")
                line("                bytes: counted.bytes > empty.bytes ? counted.bytes - empty.bytes : 0")
                line("            )")
                line("        }")
                line("")
                line("        /// The allocation calls and bytes of an async `body`, as `awaited(_:_:isDeep:)` counts its calls.")
                line("        static func amounts(_ call: Swift.String, _ body: () async -> Swift.Void) -> Amounts {")
                line("            Self.scheduled(call, body, isDeep: false)")
                line("        }")
                line("")
                line("        /// Whether callgrind runs this process to count the instructions of the calls and not their allocations.")
                line("        static let isExecuting = unsafe getenv(\"\(Self.executing)\") != nil")
                line("")
                line("        /// Runs `body` with callgrind collecting, which it does nowhere else in the process.")
                line("        @inline(never)")
                line("        static func execute(_ body: () -> Swift.Void) {")
                line("            counted_callgrind_toggle()")
                line("            body()")
                line("            counted_callgrind_toggle()")
                line("        }")
                line("")
                line("        /// The fewest calls and the fewest bytes of `amounts`, which is not empty.")
                line("        private static func least(_ amounts: [Amounts]) -> Amounts {")
                line("            (calls: amounts.map(\\.calls).sorted()[0], bytes: amounts.map(\\.bytes).sorted()[0])")
                line("        }")
                line("")
                line("        /// Allocation calls made and bytes allocated.")
                line("        typealias Amounts = (calls: Swift.UInt, bytes: Swift.UInt)")
                line("")
                line("        private struct Thrown: Swift.Error {}")
                line("")
                line("        /// Throws and catches one error of each kind of throw. The first throw of a process allocates what later")
                line("        /// ones do not, so it happens before any counted call.")
                line("        static let firstThrow: Swift.Void = {")
                line("            do { try Self.throwUntyped() } catch {}")
                line("            do throws(Thrown) { try Self.throwTyped() } catch {}")
                line("        }()")
                line("")
                line("        @inline(never)")
                line("        private static func throwUntyped() throws { throw Thrown() }")
                line("")
                line("        @inline(never)")
                line("        private static func throwTyped() throws(Thrown) { throw Thrown() }")
                line("")
                line("        /// Counts `body`, prints the count of `call` for census, and expects it to hold: no allocation when")
                line("        /// `expected` is 0, at most `expected` otherwise. `call` names the declaration as `Owner.name(label:)`.")
                line("        static func record(_ call: Swift.String, expected: Swift.UInt, _ body: () -> Swift.Void) {")
                line("            Self.report(call, expected: expected, count: Self.calls(call, body))")
                line("        }")
                line("")
                line("        /// Counts an async `body` as `record(_:expected:_:)` counts a synchronous one: it runs to its end on")
                line("        /// the calling thread, and the count is past that of an empty async body run the same way and past the")
                line("        /// jobs the runtime made to schedule work on the driver, which it makes only because the body runs there.")
                line("        static func record(_ call: Swift.String, expected: Swift.UInt, _ body: () async -> Swift.Void) {")
                line("            Self.report(call, expected: expected, count: Self.awaited(call, body))")
                line("        }")
                line("")
                line("        /// Counts an async `body` that forwards to `forwarded`, and expects no more than that call makes, counted")
                line("        /// the same way just before it. Both start on a task whose stack was made deep first: a call that starts")
                line("        /// deeper on a task's stack can need one more piece of it, which is no allocation of the call.")
                line("        static func record(_ call: Swift.String, within forwarded: () async -> Swift.Void, _ body: () async -> Swift.Void) {")
                line("            let expected = Self.awaited(call, forwarded, isDeep: true)")
                line("            let count = Self.awaited(call, body, isDeep: true)")
                line("            Self.report(call, expected: expected, count: count)")
                line("        }")
                line("")
                line("        private static func awaited(")
                line("            _ call: Swift.String,")
                line("            _ body: () async -> Swift.Void,")
                line("            isDeep: Swift.Bool = false")
                line("        ) -> Swift.UInt {")
                line("            Self.scheduled(call, body, isDeep: isDeep).calls")
                line("        }")
                line("")
                line("        /// What an async `body` makes past an empty one, less the jobs the runtime made to schedule work on the driver.")
                line("        private static func scheduled(_ call: Swift.String, _ body: () async -> Swift.Void, isDeep: Swift.Bool) -> Amounts {")
                line("            var scheduled: Swift.UInt = 0")
                line("            return Self.amounts(call, { scheduled = Driver.run(isDeep: isDeep, body) }, idle: { _ = Driver.run(isDeep: isDeep) {} }, besides: { scheduled })")
                line("        }")
                line("")
                line("        /// Takes and gives back \(Self.room >> 20) MiB of the task's stack in one piece, which the task keeps for the")
                line("        /// calls after it, far past the frames of any call. No byte of it is written, so no page of it is used.")
                line("        /// The runtime's two functions are looked up by name, which Swift reserves for itself in a declaration,")
                line("        /// and called as C functions, which pass one word and return one the same way.")
                line("        @inline(never)")
                line("        static func deepen() {")
                line("            let room = unsafe Self.stackAllocate(\(Self.room))")
                line("            unsafe Self.stackDeallocate(room)")
                line("        }")
                line("")
                line("        private static let stackAllocate = unsafe Self.runtime(\"swift_task_alloc\", as: (@convention(c) (Swift.Int) -> Swift.UnsafeMutableRawPointer).self)")
                line("")
                line("        private static let stackDeallocate = unsafe Self.runtime(\"swift_task_dealloc\", as: (@convention(c) (Swift.UnsafeMutableRawPointer) -> Swift.Void).self)")
                line("")
                line("        private static func runtime<Function>(_ name: Swift.String, as type: Function.Type) -> Function {")
                line("            unsafe Swift.unsafeBitCast(dlsym(dlopen(nil, RTLD_NOW), name)!, to: type)")
                line("        }")
                line("")
                line("        /// Prints the counts of `call` at `size` elements, for the command to read against those at its other sizes.")
                line("        /// Under callgrind it closes the count of the instructions instead, under the name of the call and the size.")
                line("        static func grown(_ call: Swift.String, size: Swift.Int, _ amounts: Amounts) {")
                line("            guard !Self.isExecuting else {")
                line("                unsafe counted_callgrind_dump(\"\\(call)\\t\\(size)\")")
                line("                return")
                line("            }")
                line("            Swift.print(\"\(Self.Marker.grown)\\t\\(call)\\t\\(size)\\t\\(amounts.calls)\\t\\(amounts.bytes)\\t\(module)\")")
                line("            _ = fflush(nil)")
                line("        }")
                line("")
                line("        /// Prints `call` as timed out for census and ends the process at once, past a thread that never returns.")
                line("        static func timedOut(_ call: Swift.String) -> Swift.Never {")
                line("            Swift.print(\"\(Self.Marker.timedOut)\\t\\(call)\\t\\(Self.secondsPerCall)\\t\(module)\")")
                line("            _ = fflush(nil)")
                line("            _exit(1)")
                line("        }")
                line("")
                line("        static func report(_ call: Swift.String, expected: Swift.UInt, count: Swift.UInt) {")
                line("            Swift.print(\"\(Self.Marker.counted)\\t\\(call)\\t\\(count)\\t\\(expected)\\t\(module)\")")
                line("            _ = fflush(nil)")
                line("            #expect(expected == 0 ? count == 0 : count <= expected, \"\\(call)\")")
                line("        }")
                line("")
                line("        /// The executor an async counted body runs on: the calling thread takes each of its jobs in turn,")
                line("        /// until the body returns. A job that is not a task is one the runtime made to schedule work on this")
                line("        /// executor, such as an actor's turn, and is counted in `scheduled`.")
                line("        final class Driver: TaskExecutor, @unchecked Swift.Sendable {")
                line("            /// A lock of Dispatch: Synchronization's names, such as `AtomicRepresentation`, clash with a counted")
                line("            /// module's own.")
                line("            private let lock = DispatchSemaphore(value: 1)")
                line("            private var jobs: [UnownedJob] = []")
                line("            private var done = false")
                line("            private var scheduled: Swift.UInt = 0")
                line("")
                line("            private func locked<Result>(_ body: () -> Result) -> Result {")
                line("                lock.wait()")
                line("                defer { lock.signal() }")
                line("                return body()")
                line("            }")
                line("")
                line("            func enqueue(_ job: consuming ExecutorJob) {")
                line("                let job = UnownedJob(job)")
                line("                let isScheduling = kind(of: job) != 0")
                line("                locked {")
                line("                    if isScheduling { scheduled += 1 }")
                line("                    jobs.append(job)")
                line("                }")
                line("            }")
                line("")
                line("            /// Not inlined, so an empty idle body takes the same path as a counted one.")
                line("            @inline(never)")
                line("            static func run(isDeep: Swift.Bool, _ body: () async -> Swift.Void) -> Swift.UInt {")
                line("                withoutActuallyEscaping(body) { escapable in")
                line("                    nonisolated(unsafe) let operation = escapable")
                line("                    let driver = Driver()")
                line("                    Task.detached(executorPreference: driver) {")
                line("                        if isDeep { Allocations.deepen() }")
                line("                        await operation()")
                line("                        driver.locked { driver.done = true }")
                line("                    }")
                line("                    while !driver.locked({ driver.done }) {")
                line("                        let job = driver.locked { driver.jobs.isEmpty ? nil : driver.jobs.removeFirst() }")
                line("                        if let job { unsafe job.runSynchronously(on: driver.asUnownedTaskExecutor()) }")
                line("                    }")
                line("                    return driver.locked { driver.scheduled }")
                line("                }")
                line("            }")
                line("        }")
                line("")
                line("        #if os(macOS)")
                line("            private typealias Counted_Count = Apple.Darwin.Memory.Allocation.Count")
                line("        #else")
                line("            private typealias Counted_Count = Linux.Memory.Allocation.Count")
                line("        #endif")
                line("")
                line("        /// What the process allocates, on every thread, while `body` runs. Not inlined, so the run that warms a")
                line("        /// body takes the same path as the run that is counted.")
                line("        @inline(never)")
                line("        static func count(_ body: () -> Swift.Void) -> Amounts {")
                line("            let before = Self.settled()")
                line("            body()")
                line("            let after = Self.settled()")
                line("            return (calls: after.calls.rawValue - before.calls.rawValue, bytes: after.bytes.rawValue - before.bytes.rawValue)")
                line("        }")
                line("")
                line("        /// The process's count once no thread adds to it: the tasks a call starts may still run, and end, after it")
                line("        /// returns, and what they allocate is the call's. A count that never holds still is read after 2000 waits.")
                line("        private static func settled() -> Counted_Count {")
                line("            var last = Counted_Count.capture()")
                line("            var quiet = 0")
                line("            var waits = 0")
                line("            while quiet < 3 && waits < 2000 {")
                line("                _ = usleep(100)")
                line("                waits += 1")
                line("                let next = Counted_Count.capture()")
                line("                quiet = next == last ? quiet + 1 : 0")
                line("                last = next")
                line("            }")
                line("            return last")
                line("        }")
                if !plan.values.isEmpty { line("") }
                for value in plan.values {
                    line(
                        "        nonisolated(unsafe) private static let \(value.name): \(Self.selecting(selected, of: module, in: Fleet.Counted.qualified(value.type))) = \(written(value.expression))",
                        owner: value.name
                    )
                }
                for call in plan.calls {
                    line("")
                    line("        @Testing::Test", owner: call.test)
                    line("        func `\(call.test)`() {", owner: call.test)
                    for setup in call.setup { line("            \(written(setup))", owner: call.test) }
                    let bound = call.forwarded.map { "within: { Benchmark.consume(\(written($0))) }" } ?? "expected: \(call.expected)"
                    line("            Self.record(\"\(call.test)\", \(bound)) { Benchmark.consume(\(written(call.expression))) }", owner: call.test)
                    line("        }", owner: call.test)
                }
                for call in plan.growth {
                    line("")
                    line("        @Testing::Test", owner: call.test)
                    line("        func `\(call.test)`() {", owner: call.test)
                    for sized in call.sizes {
                        line("            do {", owner: call.test)
                        for setup in sized.setup { line("                \(written(setup))", owner: call.test) }
                        line("                let amounts = Self.amounts(\"\(call.test)\") { Benchmark.consume(\(written(sized.expression))) }", owner: call.test)
                        line("                Self.grown(\"\(call.test)\", size: \(sized.size), amounts)", owner: call.test)
                        line("            }", owner: call.test)
                    }
                    line("        }", owner: call.test)
                }
                line("    }")
                line("#endif")
                self.text = lines.joined(separator: "\n") + "\n"
                self.module = module
                self.owners = owners
            }
        }
    }

    extension Fleet.Counted.Suite {
        package static let names = "Names.swift"

        package static func names(
            _ shadowed: [Swift.String],
            module: Swift.String,
            imports: [Swift.String],
            guarded: [Swift.String] = []
        ) -> Swift.String {
            let modules = Swift.Set(imports + guarded + [module])
            let lines =
                ["#if (os(macOS) || os(Linux)) && !DEBUG"] + Self.imports(of: (imports + [module]).filter { $0 != "Testing" }, guarded: guarded) + [""]
                + shadowed.map { "    typealias \(alias(of: $0)) = \(modules.contains($0) ? "\($0)::\($0)" : $0)" } + ["#endif"]
            return lines.joined(separator: "\n") + "\n"
        }

        static func isEmptySequenceUsed(by plan: Fleet.Counted.Plan) -> Swift.Bool {
            let grown = plan.growth.flatMap(\.sizes).flatMap { $0.setup + [$0.expression] }
            let written = plan.values.flatMap { [$0.type, $0.expression] } + plan.calls.flatMap(\.written) + grown
            return written.contains { $0.contains("\(Fleet.Counted.Standard.empty)<") }
        }

        static func nested(_ index: Swift.Int) -> Swift.String { "Counted_Type\(index + 1)" }

        static func nested(in plan: Fleet.Counted.Plan) -> [Swift.String] {
            var found: Swift.Set<Swift.String> = []
            let written = plan.values.map(\.expression) + plan.calls.flatMap(\.written)
            let grown = plan.growth.flatMap(\.sizes).flatMap { $0.setup + [$0.expression] }
            for expression in written + grown { found.formUnion(paths(in: expression)) }
            return found.sorted { ($0.count, $0) > ($1.count, $1) }
        }

        static func paths(in expression: Swift.String) -> [Swift.String] {
            let masked = Fleet.Counted.masked(expression)
            return masked.ranges(of: ".`Type`").compactMap { range in
                let end = masked.distance(from: masked.startIndex, to: range.lowerBound)
                let length = masked[..<range.lowerBound].reversed().prefix { $0.isLetter || $0.isNumber || "_.`:".contains($0) }.count
                let path = expression.dropFirst(end - length).prefix(length)
                let first = path.first
                guard let first, first.isLetter || first == "_" || first == "`" else { return nil }
                return Swift.String(path) + ".`Type`"
            }
        }

        static func aliased(_ expression: Swift.String, _ nested: [Swift.String]) -> Swift.String {
            nested.enumerated().reduce(expression) { $0.replacing($1.element, with: Self.nested($1.offset)) }
        }

        static func alias(of name: Swift.String) -> Swift.String { "Counted_\(name)" }

        static func selecting(_ paths: [Swift.String], of module: Swift.String, in text: Swift.String) -> Swift.String {
            func isWord(_ character: Swift.Character?) -> Swift.Bool {
                character.map { $0.isLetter || $0.isNumber || $0 == "_" } ?? false
            }
            return paths.reduce(text) { text, path in
                guard let dot = path.lastIndex(of: ".") else { return text }
                let selected = "\(path[...dot])\(module)::\(path[path.index(after: dot)...])"
                var result = ""
                var copied = text.startIndex
                for range in text.ranges(of: path) {
                    let before = text[..<range.lowerBound]
                    guard !isWord(before.last), before.last != "." || before.hasSuffix("Swift."),
                        !isWord(text[range.upperBound...].first)
                    else { continue }
                    result += text[copied..<range.lowerBound]
                    result += selected
                    copied = range.upperBound
                }
                return result + text[copied...]
            }
        }

        static func imports(of modules: [Swift.String], guarded: [Swift.String]) -> [Swift.String] {
            let modules = Swift.Set(modules)
            return modules.sorted().map { "    import \($0)" }
                + Swift.Set(guarded).subtracting(modules + ["Testing"]).sorted().flatMap { name in
                    ["    #if canImport(\(name))", "        import \(name)", "    #endif"]
                }
        }
    }

    extension Fleet.Counted.Suite {
        package static let name = "Allocations"

        package static let limit = 30

        package static let samples = 21

        package static let room = 16 << 20

        package static let runs = 10

        package static let progress = "COUNTED_PROGRESS"

        package static let executing = "COUNTED_INSTRUCTIONS"

        package static func patience(_ limit: Swift.Int) -> Swift.Int { 2 * limit + 30 }
    }
#endif
