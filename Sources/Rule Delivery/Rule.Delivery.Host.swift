#if Command && !os(Windows)
    import Environment
    import Process
    internal import Rule

    extension Rule.Delivery {
        package enum Host {}
    }

    extension Rule.Delivery.Host {
        static var address: Swift.String {
            guard let stated = Environment.read("RULE_GUIDANCE"), !stated.isEmpty else { return "https://rule.codes/guidance.json" }
            return stated
        }

        package static func ask(_ query: Swift.String, within limit: Swift.Duration) -> Swift.String? {
            let milliseconds = Swift.Int(limit / .milliseconds(1))
            let fraction = Swift.String(milliseconds % 1_000 + 1_000).dropFirst()
            let output: Process.Output
            do throws(Process.Error) {
                output = try Process.Spawn.run(
                    .init(
                        executable: "/usr/bin/curl",
                        arguments: ["--silent", "--fail", "--location", "--max-time", "\(milliseconds / 1_000).\(fraction)", address + "?" + query],
                        stdin: .null,
                        stdout: .pipe,
                        stderr: .null,
                        timeout: limit,
                        grace: .milliseconds(50)
                    )
                )
            } catch {
                return nil
            }
            return output.succeeded ? output.output : nil
        }
    }
#endif
