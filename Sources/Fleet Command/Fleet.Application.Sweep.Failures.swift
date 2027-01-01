#if Command
    package import Command
    import Console
    import File_System
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Composition

    extension Fleet.Application.Sweep {
        package struct Failures: Sendable, Command::Command.`Protocol` {
            package var folders: [Swift.String]
            package var whole: Swift.String

            package init(folders: [Swift.String] = [], whole: Swift.String = "") {
                self.folders = folders
                self.whole = whole
            }
        }
    }

    extension Fleet.Application.Sweep.Failures {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "failures",
                abstract: "Print the lines of the logs that name a failed test, so that the job's log shows them.",
                discussion: """
                    Each file named *.log in a folder, at any depth, that names a failed test, an issue a test recorded, a \
                    compiler error or a crash is one group of the job's log: those lines, each with the three after it, at \
                    most 200 lines of 400 characters. With --whole, a log whose path holds one of these names (separated by \
                    spaces) is printed whole, whatever it holds. A folder that does not exist has no logs. The exit \
                    status is 0, or 2 when a log could not be read.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(\.whole, name: .long(.literal("whole")), placeholder: "names", help: .init(abstract: "Print each log whose path holds one of these names whole."))
                Command::Command.Positional<Self, Swift.String>.Many(
                    \.folders,
                    name: "folders",
                    placeholder: "folder",
                    help: .init(abstract: "A folder that holds build and test logs.")
                )
            }
        }

        package static func isFailure(_ line: Swift.Substring) -> Swift.Bool {
            if ["recorded an issue", "✘", ": error:", "Fatal error", "Crash"].contains(where: { line.contains($0) }) { return true }
            for start in ["Test run with ", "Test Case "] {
                if let range = line.firstRange(of: start), line[range.upperBound...].contains(" failed") { return true }
            }
            guard let range = line.firstRange(of: " tests, with "), line.contains("Executed ") else { return false }
            return line[range.upperBound...].prefix(1).contains { "123456789".contains($0) }
        }

        package static func lines(_ log: Swift.String, width: Swift.Int = 400) -> [Swift.String] {
            var kept: [Swift.String] = []
            var after = 0
            for line in log.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
                if isFailure(line) || after > 0 && (line.hasPrefix("↳") || line.first == " ") { after = 4 }
                guard after > 0 else { continue }
                after -= 1
                kept.append(Swift.String(line.prefix(width)))
                if kept.count == 200 { break }
            }
            return kept
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            do throws(Fleet::Fleet.Error) {
                let names = whole.split(separator: " ").map(Swift.String.init)
                var failing = 0
                for folder in folders {
                    for file in try Self.files(in: folder) {
                        let isWhole = names.contains { file.contains($0) }
                        guard isWhole || file.hasSuffix(".log") else { continue }
                        let text = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path(file))
                        let lines = Self.lines(text)
                        if isWhole {
                            let all = text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).map { Swift.String($0.prefix(400)) }
                            Self.group(file, all)
                        }
                        guard !lines.isEmpty, file.hasSuffix(".log") else { continue }
                        failing += 1
                        Self.group("Failing tests: \(file)", lines)
                    }
                }
                print("Logs with failing tests: \(failing)")
            } catch {
                Console.Output.error("rule codes sweep failures: \(error)\n")
                Process.Exit.normal(2)
            }
        }

        private static func group(_ title: Swift.String, _ lines: [Swift.String]) {
            print("::group::\(title)\n\(lines.joined(separator: "\n"))\n::endgroup::")
        }

        static func files(in folder: Swift.String) throws(Fleet::Fleet.Error) -> [Swift.String] {
            guard File(try Fleet.Application.Compose.path(folder)).stat.isDirectory else { return [] }
            var files: [Swift.String] = []
            for name in try Fleet.Application.Sweep.Graph.entries(of: folder).sorted() {
                let path = "\(folder)/\(name)"
                if File(try Fleet.Application.Compose.path(path)).stat.isDirectory {
                    files += try Self.files(in: path)
                } else {
                    files.append(path)
                }
            }
            return files
        }
    }
#endif
