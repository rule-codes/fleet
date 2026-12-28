#if Command
    import Fleet
    import Testing

    @testable import Fleet_Composition

    extension `Fleet.Composition Tests` {
        @Suite struct Trace {}
    }

    extension `Fleet.Composition Tests`.Trace {
        static func step(_ name: Swift.String, start: Swift.Int, duration: Swift.Int) -> Swift.String {
            #"{"args":{"description":"\#(name)","result":"success"},"cat":"build","dur":\#(duration),"name":"\#(name)","ph":"X","pid":1,"tid":1,"ts":\#(start)}"#
        }

        static let lane = #"{"args":{"name":"Lane 1"},"dur":0,"name":"thread_name","ph":"M","pid":1,"tid":1,"ts":0}"#

        static let steps: [Fleet.Composition.Trace.Step] = [
            .init(name: "Create build description", start: 5, duration: 20), .init(name: "Compiling Lens.swift", start: 30, duration: 7),
        ]

        static let written = steps.map { step($0.name, start: $0.start, duration: $0.duration) }

        @Test func `a trace that ended holds its steps, and no lane`() throws {
            let trace = try Fleet.Composition.Trace(reading: "[\n\((Self.written + [Self.lane]).joined(separator: ",\n"))\n]\n")
            #expect(trace == .init(steps: Self.steps, isCut: false))
        }

        @Test(arguments: ["", ",\n", ",\n{\"args\":{\"descr"])
        func `a trace whose build was killed holds the steps that ended`(rest: Swift.String) throws {
            let trace = try Fleet.Composition.Trace(reading: "[\n" + Self.written.joined(separator: ",\n") + rest)
            #expect(trace == .init(steps: Self.steps, isCut: true))
        }

        @Test func `a build killed before its first step ended leaves a trace of no steps`() throws {
            #expect(try Fleet.Composition.Trace(reading: "[\n") == .init(steps: [], isCut: true))
        }

        @Test(arguments: [
            ("", "the build wrote no trace"),
            ("error: x\n", "the trace does not begin as one"),
            ("[\n{\"ph\n\(written[0])\n]\n", "line 2 of the trace is no event"),
            ("[\n{\"name\":\"a\",\"ph\":\"X\",\"ts\":1}\n]\n", "line 2 of the trace is a step without its time"),
        ])
        func `a text that is no trace says why`(text: Swift.String, said: Swift.String) {
            #expect(throws: Fleet.Error.configuration(said)) { try Fleet.Composition.Trace(reading: text) }
        }
    }
#endif
