#if Command
    package import File_System
    package import Git
    package import Git_Client
    import Fleet

    extension Fleet.Application.Lint {
        package enum Message {}
    }

    extension Fleet.Application.Lint.Message {
        package static let hand: Swift.String = "Written-by: hand"

        package static func faults(in message: Swift.String, trailer: Swift.String? = nil) -> [Swift.String] {
            var lines = message.split(separator: "\n", omittingEmptySubsequences: false)
            Self.trim(&lines)
            guard let subject = lines.first else { return [] }
            var faults: [Swift.String] = []
            if subject.count > 72 {
                faults.append("its first line is \(subject.count) characters, and at most 72 are allowed")
            }
            let separated = lines.dropFirst().prefix(1).allSatisfy { $0.allSatisfy(\.isWhitespace) }
            if !separated { faults.append("its second line is not empty") }
            if let trailer {
                let count = lines.count
                lines = [subject] + lines.dropFirst().filter { line in !Self.is(line, trailer) && !Self.is(line, Self.hand) }
                switch count - lines.count {
                case 0:
                    faults.append(
                        "it does not say who wrote it: a session's own commit ends with the line \"\(trailer)\", one of "
                            + "edits made by hand with \"\(Self.hand)\""
                    )

                case 1: break

                case let marks:
                    faults.append("it says \(marks) times who wrote it, and one line says it")
                }
                Self.trim(&lines)
            }
            let body = lines.dropFirst(separated ? 2 : 1).count
            if body > 5 { faults.append("its body is \(body) lines, and at most 5 are allowed") }
            return faults
        }

        private static func trim(_ lines: inout [Swift.Substring]) {
            while let last = lines.last, last.allSatisfy(\.isWhitespace) { lines.removeLast() }
        }

        private static func `is`(_ line: Swift.Substring, _ mark: Swift.String) -> Swift.Bool {
            line.hasPrefix(mark) && line.dropFirst(mark.count).allSatisfy(\.isWhitespace)
        }

        package static func unpushed(at root: File.Path, git: Git.Client, trailer: Swift.String? = nil) -> [Swift.String] {
            do throws(Git.Client.Error) {
                let head = try git.head(at: root)
                let pushed: Git.Object.ID
                do throws(Git.Client.Error) {
                    pushed = try git.head("@{upstream}", at: root)
                } catch {
                    pushed = try git.head("refs/remotes/origin/main", at: root)
                }
                return try git.commits(after: pushed, through: head, at: root).flatMap { commit in
                    faults(in: commit.message, trailer: trailer).map { fault in
                        "commit \("\(commit.id)".prefix(12)): error: [commit message] \(fault); it is not pushed yet, so amend or rebase it"
                            + (trailer == nil ? "" : " if it is your own, and push it as it is if a person committed it by hand")
                    }
                }
            } catch {
                return []
            }
        }
    }
#endif
