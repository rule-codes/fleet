#if Command
    import Environment
    package import Git
    import Git_Client
    import Process
    package import Fleet

    import struct Swift.String

    #if os(Windows)
        import WinSDK
    #endif

    extension Fleet.CI.Validation {
        package enum Index {}
    }

    extension Fleet.CI.Validation.Index {
        package static func paths(
            in root: String,
            environment: [String: String] = Environment.Snapshot.current().values,
            executable: String = Git.Client.installed
        ) throws(Fleet::Fleet.CI.Validation.Defect) -> [Git.Path] {
            let result = try git(
                ["ls-files", "--stage", "-z"],
                in: root,
                environment: environment,
                executable: executable
            )
            guard result.status == 0 else {
                let said = Swift.String(decoding: result.error, as: Swift.UTF8.self)
                throw .unreadableSubject(root: root, reason: "git ls-files ended with \(result.status): \(said)")
            }
            let records = result.output.split(separator: 0, omittingEmptySubsequences: false)
            guard records.last?.isEmpty == true else {
                throw .unreadableSubject(root: root, reason: "git ls-files gave a list that does not end")
            }
            var paths: [Git.Path] = []
            for record in records.dropLast() {
                let header = record.prefix { $0 != 9 }
                let stage = header.split(separator: 32).dropFirst(2)
                let path = Swift.String(decoding: record.dropFirst(header.count + 1), as: Swift.UTF8.self)
                guard stage.elementsEqual([[48]]), let path = Git.Path(rawValue: path)
                else { throw .unreadableSubject(root: root, reason: Self.unread(record)) }
                paths.append(path)
            }
            return paths
        }

        private static func unread(_ record: [UInt8].SubSequence) -> String {
            "git ls-files gave a record that cannot be read: \(Swift.String(decoding: record, as: Swift.UTF8.self))"
        }

        static func retryingTransientWindowsFailures<T, Failure: Swift.Error>(
            _ operation: () throws(Failure) -> T
        ) throws(Failure) -> T {
            #if os(Windows)
                for milliseconds: UInt32 in [50, 100, 200, 400, 800, 1000, 1000, 1000, 1000] {
                    do throws(Failure) { return try operation() } catch { WinSDK.Sleep(milliseconds) }
                }
            #endif
            return try operation()
        }

        static func git(
            _ arguments: [String],
            in root: String,
            environment: [String: String],
            executable: String
        ) throws(Fleet::Fleet.CI.Validation.Defect) -> (
            status: Int32, output: [UInt8], error: [UInt8]
        ) {
            let output: Process.Output
            do throws(Process.Error) {
                output = try Self.retryingTransientWindowsFailures { () throws(Process.Error) -> Process.Output in
                    try Process.Spawn.run(
                        .init(
                            executable: executable,
                            arguments: ["-C", root] + arguments,
                            environment: controlledGitEnvironment(environment, executable: executable),
                            stdin: .inherit,
                            stdout: .pipe,
                            stderr: .pipe
                        )
                    )
                }
            } catch {
                throw .unreadableSubject(root: root, reason: "git did not start: \(error)")
            }
            guard case .exited(let code) = output.status, let listed = output.stdout, let said = output.stderr else {
                throw .unreadableSubject(root: root, reason: "git was ended: \(output.status)")
            }
            return (code, listed, said)
        }

        private static func controlledGitEnvironment(
            _ ambient: [String: String],
            executable: String
        ) -> [String: String] {
            #if os(Windows)
                let null = "NUL"
            #else
                let null = "/dev/null"
            #endif
            var environment: [String: String] = [
                "GIT_CONFIG_NOSYSTEM": "1",
                "GIT_CONFIG_GLOBAL": null,
                "HOME": null,
                "LC_ALL": "C",
                "PATH": executable.directoryPortion,
                "XDG_CONFIG_HOME": null,
            ]
            #if os(Windows)
                for name in [
                    "SystemRoot", "SystemDrive", "windir", "ComSpec",
                    "TEMP", "TMP", "USERPROFILE", "ALLUSERSPROFILE",
                ] {
                    if let value = ambient.first(where: {
                        $0.key.lowercased() == name.lowercased()
                    })?.value {
                        environment[name] = value
                    }
                }
            #endif
            return environment
        }
    }
#endif
