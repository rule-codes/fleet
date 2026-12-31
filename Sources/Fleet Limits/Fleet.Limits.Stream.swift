#if Command
    package import JSON
    package import Fleet

    extension Fleet.Limits {
        package struct Stream: Sendable {
            package let ended: [(test: Test, wall: Swift.Duration)]
            package let running: Test?
            package let unended: [Test]
            package let isUnended: Swift.Bool
            package let failed: Swift.Set<Test>
            package let late: Swift.Set<Test>
            package let contained: Swift.Set<Place>
            package let skipped: [Place: Swift.String]

            package init(_ records: [JSON], root: Swift.String) {
                var tests: [Swift.String: Test] = [:]
                var started: [Swift.String: Swift.Double] = [:]
                var isUnended = false
                var last: Swift.String?
                var failed: Swift.Set<Test> = []
                var wrong: Swift.Set<Test> = []
                var ended: [(test: Test, wall: Swift.Duration)] = []
                var contained: Swift.Set<Place> = []
                var skipped: [Place: Swift.String] = [:]
                for record in records {
                    let payload = record["payload"]
                    if Self.text(record["kind"]) == "test" {
                        guard Self.text(payload["kind"]) == "function", let id = Self.text(payload["id"]) else { continue }
                        let place = Self.place(payload["sourceLocation"], root: root)
                        tests[id] = Test(id: id, name: Self.text(payload["displayName"]) ?? Self.text(payload["name"]) ?? id, place: place)
                        if let place { contained.insert(place) }
                        continue
                    }
                    switch Self.text(payload["kind"]) {
                    case "runStarted": isUnended = true
                    case "runEnded": isUnended = false
                    default: break
                    }
                    if Self.text(payload["kind"]) == "testSkipped", let test = Self.text(payload["testID"]).flatMap({ tests[$0] }),
                        let place = test.place
                    {
                        skipped[place] = Self.comment(of: payload)
                    }
                    if Self.isFailure(payload), let test = Self.text(payload["testID"]).flatMap({ tests[$0] }) {
                        failed.insert(test)
                        if !Self.isTimeLimit(payload) { wrong.insert(test) }
                    }
                    guard let id = Self.text(payload["testID"]), let test = tests[id], let instant = Swift.Double(payload["instant"]["absolute"])
                    else { continue }
                    switch Self.text(payload["kind"]) {
                    case "testStarted":
                        started[id] = instant
                        last = id

                    case "testEnded":
                        guard let start = started[id], let wall = Self.duration(instant - start) else { continue }
                        started[id] = nil
                        ended.append((test, wall))

                    default:
                        break
                    }
                }
                self.ended = ended
                self.failed = failed
                self.late = failed.subtracting(wrong)
                self.contained = contained
                self.skipped = skipped
                self.running = last.flatMap { started[$0] == nil ? nil : tests[$0] }
                self.unended = started.sorted { ($0.value, $0.key) < ($1.value, $1.key) }.compactMap { tests[$0.key] }
                self.isUnended = isUnended
            }
        }
    }

    extension Fleet.Limits.Stream {
        private static func isFailure(_ payload: JSON) -> Swift.Bool {
            guard text(payload["kind"]) == "issueRecorded" else { return false }
            return Swift.Bool(payload["issue"]["isKnown"]) != true && text(payload["issue"]["severity"]) != "warning"
        }

        private static func isTimeLimit(_ payload: JSON) -> Swift.Bool {
            text(payload["messages"].array?.first?["text"] ?? .null)?.hasPrefix("Time limit was exceeded: ") == true
        }

        private static func duration(_ seconds: Swift.Double) -> Swift.Duration? {
            Swift.Int64(exactly: (seconds * 1e9).rounded()).map { .nanoseconds($0) }
        }

        private static func comment(of payload: JSON) -> Swift.String {
            let said = (payload["messages"].array ?? []).compactMap { message in Self.text(message["text"]) }.first ?? ""
            guard let comment = said.split(separator: " skipped: ", maxSplits: 1, omittingEmptySubsequences: false).dropFirst().first else { return "" }
            guard comment.count > 1, comment.hasPrefix("\""), comment.hasSuffix("\"") else { return Swift.String(comment) }
            return Swift.String(comment.dropFirst().dropLast())
        }

        private static func text(_ json: JSON) -> Swift.String? { Swift.String(Optional(json)) }

        private static func place(_ location: JSON, root: Swift.String) -> Fleet.Limits.Place? {
            guard let path = Self.text(location["_filePath"]) ?? Self.text(location["filePath"]), let line = Swift.Int(location["line"]) else { return nil }
            let (file, folder) = (path.replacing("\\", with: "/"), root.replacing("\\", with: "/") + "/")
            return .init(source: file.hasPrefix(folder) ? Swift.String(file.dropFirst(folder.count)) : file, line: line)
        }
    }
#endif
