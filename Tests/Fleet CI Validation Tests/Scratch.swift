#if Command
    import Foundation
    import Process
    import Fleet
    import Testing

    import struct Swift.String

    @testable import Fleet_CI_Validation

    struct Scratch: ~Copyable {
        let repository: Fleet::Fleet.Repository.Slug
        let root: String

        init(repository: Fleet::Fleet.Repository.Slug = .init(owner: "rule-codes-test", name: "fixture")) {
            self.repository = repository
            self.root = NSTemporaryDirectory() + "rule-ci-tests/" + UUID().uuidString
            do {
                try FileManager.default.createDirectory(
                    atPath: root,
                    withIntermediateDirectories: true
                )
            } catch {
                Issue.record(error, "the scratch folder was not made")
            }
        }

        var subject: Fleet.CI.Validation.Subject {
            Fleet.CI.Validation.Subject(repository: repository, root: root)
        }

        func write(_ contents: String, to relative: String) {
            let path = root + "/" + relative
            do {
                try Fleet.CI.Validation.Index.retryingTransientWindowsFailures {
                    try FileManager.default.createDirectory(
                        atPath: (path as NSString).deletingLastPathComponent,
                        withIntermediateDirectories: true
                    )
                }
                try Fleet.CI.Validation.Index.retryingTransientWindowsFailures {
                    try Data(contents.utf8).write(to: URL(fileURLWithPath: path))
                }
            } catch {
                Issue.record(error, "\(relative) was not written")
            }
        }

        func path(_ relative: String) -> String { root + "/" + relative }

        @discardableResult
        func git(_ arguments: [String], environment: [String: String]? = nil) throws(Fault) -> Int32 {
            do {
                let executable = try Process.Spawn.Executable.resolve("git")
                var merged = ProcessInfo.processInfo.environment
                if let environment {
                    merged.merge(environment) { _, value in value }
                }
                let output = try Process.Spawn.run(
                    .init(
                        executable: executable,
                        arguments: ["-C", root] + arguments,
                        environment: merged,
                        stdin: .inherit,
                        stdout: .pipe,
                        stderr: .pipe
                    )
                )
                guard case .exited(let code) = output.status else { return -1 }
                return code
            } catch {
                throw Fault(error)
            }
        }

        #if !os(Windows)
            func script(_ contents: String, at relative: String) throws(Process::Process.Error) {
                let written = try Process.Spawn.run(
                    .init(
                        executable: "/bin/sh",
                        arguments: ["-c", #"cat > "$0" && chmod 755 "$0""#, path(relative)],
                        stdin: .bytes([UInt8](contents.utf8)),
                        stdout: .pipe,
                        stderr: .pipe
                    )
                )
                #expect(written.status == .exited(code: 0))
            }
        #endif

        deinit {
            do {
                try FileManager.default.removeItem(atPath: root)
            } catch {
                Issue.record(error, "the scratch folder was not removed")
            }
        }
    }
#endif
