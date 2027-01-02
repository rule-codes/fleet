#if Command
    package import File_System
    package import Git
    package import Git_Client
    package import Fleet

    extension Fleet.Application.Lint {
        package struct Comparison: Sendable, Equatable {
            package let base: Git.Object.ID
            package let files: [Swift.String]
            package let deleted: [Swift.String]
        }
    }

    extension Fleet.Application.Lint.Comparison {
        package var removed: Swift.Bool { !deleted.isEmpty }
    }

    extension Fleet.Application.Lint.Comparison {
        package init(at given: File.Path, git: Git.Client) throws(Fleet::Fleet.Error) {
            let root = try Fleet.Application.Compose.canonical(given)
            let head: Git.Object.ID
            let upstream: Git.Object.ID
            do throws(Git.Client.Error) {
                head = try git.head(at: root)
                upstream = try git.head("refs/remotes/origin/main", at: root)
            } catch {
                throw .unmeasured(
                    "the Git checkout at \(root) has no origin/main to compare with, so what a push brings is not known; "
                        + "fetch it"
                )
            }
            let left = "cannot find where the Git checkout at \(root) left origin/main"
            let (found, shallow) = try Fleet::Fleet.Error.measuring(left) { () throws(Git.Client.Error) in
                (try git.base(of: head, and: upstream, at: root), try git.shallow(at: root))
            }
            guard let base = found else {
                let cause =
                    shallow
                    ? "the clone is shallow and does not reach that point; run `git fetch --unshallow origin`"
                    : "they share no history"
                throw .unmeasured("\(left): \(cause)")
            }
            let compared = "cannot compare the Git checkout at \(root) with origin/main"
            let (tracked, entries, paths, top) = try Fleet::Fleet.Error.measuring(compared) { () throws(Git.Client.Error) in
                (try git.changes(since: base, at: root), try git.status(at: root), try git.paths(at: root), try git.top(at: root))
            }
            let untracked = entries.filter { $0.index == .untracked }.map { Swift.String(decoding: $0.path, as: Swift.UTF8.self) }
            let package = Fleet.Application.Lint.folder(of: "\(root)", in: top)
            func present(_ relative: Swift.String) -> Swift.Bool {
                File.Path(checking: "\(root)/\(relative)").map { File($0).stat.isFile } == true
            }
            self.base = base
            self.files = Fleet.Application.Lint.changed(tracked + untracked, among: paths, package: package)
                .filter(present)
            self.deleted = tracked.compactMap { entry in
                guard entry.hasPrefix(package), entry.hasSuffix(".swift") else { return nil }
                let local = Swift.String(entry.dropFirst(package.count))
                return present(local) ? nil : local
            }
        }
    }

    extension Fleet.Application.Lint.Comparison {
        package func empty(subject: Swift.String, messages: Swift.Int = 0, counts: Swift.Int = 0, readmes: Swift.Int = 0) -> Swift.String {
            let commit = "\(base)".prefix(12)
            let selection =
                removed
                ? "no Swift file that differs from origin/main at \(commit) is left to lint"
                : "no Swift file differs from origin/main at \(commit)"
            let errors =
                (messages > 0 ? ["\(messages) errors in commit messages"] : []) + (counts > 0 ? ["\(counts) errors in hand-written counts"] : [])
                + (readmes > 0 ? ["\(readmes) errors in README.md"] : [])
            let outcome = errors.isEmpty ? "(exit 0)" : "\(errors.joined(separator: ", ")) (exit 1)"
            return "rule codes lint: \(subject), changed files: \(selection); nothing was linted \(outcome)"
        }

        static func contents(
            of files: [Swift.String],
            at commit: Git.Object.ID,
            prefix: Swift.String,
            in root: File.Path,
            git: Git.Client
        ) throws(Fleet::Fleet.Error) -> [Swift.String: [Swift.UInt8]] {
            let what = "cannot read the changed files as they were at \("\(commit)".prefix(12))"
            let contents = try Fleet::Fleet.Error.measuring(what) { () throws(Git.Client.Error) in
                try git.contents(of: files.compactMap { Git.Path(rawValue: prefix + $0) }, at: commit, in: root)
            }
            return contents.reduce(into: [:]) { $0[Swift.String($1.key.description.dropFirst(prefix.count))] = $1.value }
        }

        static func pending(
            _ after: [Git.Status.Entry],
            before: [Git.Status.Entry],
            package: Swift.String
        ) -> [Swift.String] {
            let dirty = Swift.Set(before.map(\.path))
            return
                after
                .filter { $0.index != .untracked && !dirty.contains($0.path) }
                .map { entry in
                    let path = Swift.String(decoding: entry.path, as: Swift.UTF8.self)
                    let file = path.hasPrefix(package) ? Swift.String(path.dropFirst(package.count)) : path
                    return "rule codes lint: \(file) was committed and the repair changed it: "
                        + "a new change that still has to be committed"
                }
        }
    }
#endif
