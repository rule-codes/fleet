#if Command
    import Cardinal
    package import File_System
    package import Git
    package import Git_Client
    import Fleet

    extension Fleet.Application.Lint {
        package enum Message {}
    }

    extension Fleet.Application.Lint.Message {
        package static func faults(in message: Swift.String) -> [Swift.String] {
            var lines = message.split(separator: "\n", omittingEmptySubsequences: false)
            while let last = lines.last, last.allSatisfy(\.isWhitespace) { lines.removeLast() }
            guard let subject = lines.first else { return [] }
            var faults: [Swift.String] = []
            if subject.count > 72 {
                faults.append("its first line is \(subject.count) characters, and at most 72 are allowed")
            }
            let separated = lines.dropFirst().prefix(1).allSatisfy { $0.allSatisfy(\.isWhitespace) }
            if !separated { faults.append("its second line is not empty") }
            let body = lines.dropFirst(separated ? 2 : 1).count
            if body > 5 { faults.append("its body is \(body) lines, and at most 5 are allowed") }
            return faults
        }

        package static func unpushed(at root: File.Path, git: Git.Client) -> [Swift.String] {
            do throws(Git.Client.Error) {
                let head = try git.head(at: root)
                let pushed: Git.Object.ID
                do throws(Git.Client.Error) {
                    pushed = try git.head("@{upstream}", at: root)
                } catch {
                    pushed = try git.head("refs/remotes/origin/main", at: root)
                }
                let written = try git.commits(after: pushed, through: head, at: root)
                let upstream = try followed(after: pushed, written: written.count, at: root, git: git)
                return written.filter { !upstream.contains($0.id) }.flatMap { commit in
                    faults(in: commit.message).map { fault in
                        "commit \("\(commit.id)".prefix(12)): error: [commit message] \(fault); it is not pushed yet, so amend or rebase it"
                    }
                }
            } catch {
                return []
            }
        }

        private static func followed(
            after pushed: Git.Object.ID,
            written: Swift.Int,
            at root: File.Path,
            git: Git.Client
        ) throws(Git.Client.Error) -> Swift.Set<Git.Object.ID> {
            let unpushed = try git.count(of: "\(pushed)..HEAD", at: root)
            guard unpushed > Cardinal(Swift.UInt(written)) else { return [] }
            let all = try git.count(of: "HEAD", at: root)
            let parents = try git.parents(limit: all, at: root)
            var upstream: Swift.Set<Git.Object.ID> = []
            for commit in try git.commits(since: nil, limit: all, at: root) {
                for tag in (parents[commit.id] ?? []).dropFirst() where commit.message.contains(Fleet.Application.Fork.Follow.marker("\(tag)")) {
                    upstream.formUnion(try git.commits(after: pushed, through: tag, at: root).map(\.id))
                }
            }
            return upstream
        }
    }
#endif
