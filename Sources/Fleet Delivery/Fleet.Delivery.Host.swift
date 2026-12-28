#if Command && !os(Windows)
    import Process
    internal import Fleet

    extension Fleet.Delivery {
        package enum Host {}
    }

    extension Fleet.Delivery.Host {
        package static func address(stated: Swift.String?) -> Swift.String {
            guard let stated, !stated.isEmpty else { return "https://rule.codes/guidance.json" }
            return stated
        }

        package static func ask(_ address: Swift.String, within limit: Swift.Duration, by program: Swift.String) -> Swift.String? {
            let (seconds, attoseconds) = limit.components
            let thousandths = "00\(attoseconds / 1_000_000_000_000_000)".suffix(3)
            let output: Process.Output
            do throws(Process.Error) {
                output = try Process.Spawn.run(
                    .init(
                        executable: program,
                        arguments: ["--silent", "--fail", "--location", "--max-time", "\(seconds).\(thousandths)", address],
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
