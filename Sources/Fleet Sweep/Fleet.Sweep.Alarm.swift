#if Command
    package import JSON
    internal import Fleet

    extension Fleet.Sweep {
        package struct Alarm: Swift.Sendable, Swift.Equatable {
            package let check: Swift.String
            package let run: Swift.String
            package let now: Swift.String
            package let machine: Swift.Bool
            package let red: Swift.Bool

            package init(check: Swift.String, run: Swift.String, now: Swift.String, machine: Swift.Bool = false, red: Swift.Bool = false) {
                self.check = check
                self.run = run
                self.now = now
                self.machine = machine
                self.red = red
            }
        }
    }

    extension Fleet.Sweep.Alarm {
        static let since = "Not measured since: "
        static let failing = "Red since: "

        package var title: Swift.String {
            if red { return "The \(check) build is red" }
            return machine ? "The machine or the network fails the \(check) check of the sweep" : "The \(check) check of the sweep does not measure"
        }

        package func open(issues: JSON) -> (number: Swift.Int, body: Swift.String)? {
            for issue in issues.array ?? [] where Swift.String(issue["title"]) == title {
                if let number = Swift.Int(issue["number"]) { return (number, Swift.String(issue["body"])) }
            }
            return nil
        }

        package func body(reason: Swift.String, earlier: Swift.String?) -> Swift.String {
            let mark = red ? Self.failing : Self.since
            let first = earlier?.split(whereSeparator: \.isNewline).first { $0.hasPrefix(mark) }.map { Swift.String($0.dropFirst(mark.count)) }
            if red {
                return """
                    The \(check) build fails: a package does not build. It stays red until a run builds all of them and closes this issue.

                    \(mark)\(first ?? now)

                    Last red run: \(run)

                    \(reason)

                    """
            }
            let found =
                machine
                ? "The machine or the network failed three times in a row while the \(check) check of the sweep measured a package. That says nothing of the package, which stays owed, until a run in which this does not happen closes this issue."
                : "The \(check) check of the sweep has not measured. Its results do not count and its work stays owed, until a run measures again and closes this issue."
            return """
                \(found)

                \(Self.since)\(first ?? now)

                Last run that did not measure: \(run)

                Reason: \(reason)

                """
        }

        package var measured: Swift.String {
            red ? "This run built green: \(run)" : "This run measured again: \(run)"
        }
    }
#endif
