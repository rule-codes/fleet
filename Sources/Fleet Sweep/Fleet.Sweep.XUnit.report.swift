#if Command
    import JSON
    import Fleet

    extension Fleet.Sweep.XUnit {
        package static func report(of events: Swift.String) -> Swift.String? {
            var names: [Swift.String: (suite: Swift.String, name: Swift.String)] = [:]
            var order: [Swift.String] = []
            var began: [Swift.String: Swift.Double] = [:]
            var ended: Swift.Set<Swift.String> = []
            var times: [Swift.String: Swift.Double] = [:]
            var within: [Swift.String: [Swift.String]] = [:]
            var cases: [Swift.String] = []
            for line in events.split(whereSeparator: \.isNewline) {
                let record: JSON
                do throws(JSON.Error) { record = try JSON.parse(Swift.String(line)) } catch { return nil }
                let payload = record["payload"]
                let kind = Swift.String(payload["kind"])
                if Swift.String(record["kind"]) == "test" {
                    guard kind == "function" else { continue }
                    let id = Swift.String(payload["id"])
                    guard let test = named(id, Swift.String(payload["name"])) else { return nil }
                    names[id] = test
                    continue
                }
                if kind == "runEnded" {
                    cases += order.compactMap { id -> Swift.String? in
                        guard ended.contains(id), let test = names[id], let within = within[id] else { return nil }
                        return testcase(test, time: times[id], within: within)
                    }
                    (names, order, began, ended, times, within) = ([:], [], [:], [], [:], [:])
                    continue
                }
                let id = Swift.String(payload["testID"])
                guard names[id] != nil else { continue }
                let instant = Swift.Double(payload["instant"]["absolute"])
                switch kind {
                case "testStarted", "testSkipped":
                    if within[id] == nil { order.append(id) }
                    within[id] = kind == "testSkipped" ? ["<skipped message=\"\(escaped(comment(payload)))\" />"] : []
                    began[id] = instant
                    if kind == "testSkipped" { ended.insert(id) }

                case "testEnded":
                    ended.insert(id)
                    if let instant, let start = began[id] { times[id] = instant - start }

                case "issueRecorded":
                    guard Swift.Bool(payload["issue"]["isKnown"]) != true, symbol(payload) != "warning" else { continue }
                    within[id]?.append("<failure message=\"\(escaped(message(payload)))\" />")

                default:
                    continue
                }
            }
            return cases.isEmpty ? nil : "<testsuites><testsuite>\n\(cases.joined(separator: "\n"))\n</testsuite></testsuites>\n"
        }

        private static func named(_ id: Swift.String, _ name: Swift.String) -> (suite: Swift.String, name: Swift.String)? {
            guard !name.isEmpty, let place = id.lastIndex(of: "/"), id[..<place].hasSuffix(name) else { return nil }
            return (id[..<place].dropLast(name.count + 1).split(separator: "/", omittingEmptySubsequences: false).joined(separator: "."), name)
        }

        private static func testcase(_ test: (suite: Swift.String, name: Swift.String), time: Swift.Double?, within: [Swift.String]) -> Swift.String {
            let time = time.map { " time=\"\($0)\"" } ?? ""
            return "<testcase classname=\"\(escaped(test.suite))\" name=\"\(escaped(test.name))\"\(time)>\(within.joined())</testcase>"
        }

        private static func symbol(_ payload: JSON) -> Swift.String? {
            payload["messages"].array?.first.map { Swift.String($0["symbol"]) }
        }

        private static func message(_ payload: JSON) -> Swift.String {
            Fleet.Sweep.items(payload["messages"]).map { Swift.String($0["text"]) }.joined(separator: " ")
        }

        private static func comment(_ payload: JSON) -> Swift.String {
            let mark = " skipped: \""
            let said = Swift.String(Fleet.Sweep.items(payload["messages"]).map { Swift.String($0["text"]) }.prefix(1).joined())
            guard let range = said.firstRange(of: mark), said.hasSuffix("\"") else { return "" }
            return Swift.String(said[range.upperBound...].dropLast())
        }

        static func escaped(_ text: Swift.String) -> Swift.String {
            let references: [Swift.Character: Swift.String] = ["&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;", "\n": "&#10;"]
            return text.map { references[$0] ?? Swift.String($0) }.joined()
        }
    }
#endif
