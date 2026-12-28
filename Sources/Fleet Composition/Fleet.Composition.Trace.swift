#if Command
    import JSON
    package import Fleet

    extension Fleet.Composition {
        package struct Trace: Hashable, Sendable {
            package let steps: [Step]
            package let isCut: Swift.Bool

            package init(steps: [Step], isCut: Swift.Bool) {
                self.steps = steps
                self.isCut = isCut
            }
        }
    }

    extension Fleet.Composition.Trace {
        package init(reading text: Swift.String) throws(Fleet::Fleet.Error) {
            let lines = text.split(separator: "\n")
            guard let first = lines.first else { throw .configuration("the build wrote no trace") }
            guard first == "[" else { throw .configuration("the trace does not begin as one") }
            var steps: [Step] = []
            var isCut = true
            for index in lines.indices.dropFirst() {
                if lines[index] == "]" {
                    isCut = false
                    break
                }
                let event: JSON
                do throws(JSON.Error) {
                    event = try JSON.parse(Swift.String(lines[index].last == "," ? lines[index].dropLast() : lines[index]))
                } catch {
                    guard index == lines.indices.last else { throw .configuration("line \(index + 1) of the trace is no event") }
                    break
                }
                guard Swift.String(event["ph"]) == "X" else { continue }
                guard let start = Swift.Int(event["ts"]), let duration = Swift.Int(event["dur"]) else {
                    throw .configuration("line \(index + 1) of the trace is a step without its time")
                }
                steps.append(.init(name: Swift.String(event["name"]), start: start, duration: duration))
            }
            self.init(steps: steps, isCut: isCut)
        }
    }
#endif
