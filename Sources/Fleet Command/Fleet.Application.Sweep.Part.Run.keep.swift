#if Command
    import File_System
    import JSON
    import Fleet
    import Fleet_Composition

    extension Fleet.Application.Sweep.Part.Run {
        static func keep(tracesOf composed: Swift.String, attempt: Swift.Int, in logs: Swift.String) -> [Swift.String] {
            let folder = "\(composed)/traces"
            let numbers = Fleet.Application.Fork.Surface.entries(of: folder).compactMap { name in
                name.hasPrefix("trace-") && name.hasSuffix(".events") ? Swift.Int(name.dropFirst(6).dropLast(7)) : nil
            }
            var kept: [Swift.String] = []
            for number in numbers.sorted() {
                let name = "trace-\(attempt)-\(number).events"
                do throws(Fleet::Fleet.Error) {
                    let from = try Fleet.Application.Compose.path("\(folder)/trace-\(number).events")
                    let to = try Fleet.Application.Compose.path("\(logs)/\(name)")
                    try Fleet::Fleet.Error.naming("cannot keep \(name)") { () throws(File.System.Move.Error) in try File.System.Move.move(from: from, to: to) }
                    kept.append(name)
                } catch {
                    print("a trace is left out: \(error)")
                }
            }
            return kept
        }

        static func read(_ traces: [Swift.String], in logs: Swift.String) {
            var lines = traces.map { Self.line(of: $0, in: logs) }
            if lines.isEmpty { lines = [Self.unmeasured("", because: "no build of the part left a trace")] }
            let text = lines.map { $0.serialize() + "\n" }.joined()
            print("traces:\n\(text)", terminator: "")
            do throws(Fleet::Fleet.Error) {
                try Fleet.Application.Compose.write(text, at: "\(logs)/traces.jsonl")
            } catch {
                print("what was read of the traces is left out: \(error)")
            }
        }

        private static func line(of name: Swift.String, in logs: Swift.String) -> JSON {
            do throws(Fleet::Fleet.Error) {
                let trace = try Fleet::Fleet.Composition.Trace(
                    reading: try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(logs)/\(name)"))
                )
                return .object([("trace", .string(name)), ("state", .string(trace.isCut ? "cut" : "complete")), ("steps", .number(trace.steps.count))])
            } catch {
                return Self.unmeasured(name, because: "\(error)")
            }
        }

        private static func unmeasured(_ name: Swift.String, because reason: Swift.String) -> JSON {
            .object([("trace", .string(name)), ("state", .string("unmeasured")), ("detail", .string(reason))])
        }
    }
#endif
