#if Command
    package import File_System
    package import Git
    package import Git_Client
    package import Rule

    extension Rule.Application.Lint {
        package struct Counted: Sendable, Equatable {
            package var failing: [Swift.String] = []
            package var notes: [Swift.String] = []
        }
    }

    extension Rule.Application.Lint.Counted {
        static var subject: Swift.String { "rule codes lint: hand-written allocation counts" }

        static var folder: Swift.String { "Tests/Allocations" }

        package static func measure(at root: File.Path, git: Git.Client) async -> Rule.Application.Lint.Counted {
            do throws(Rule::Rule.Error) {
                return try await compile(at: root, git: git)
            } catch {
                return Self(notes: ["\(subject): nothing was compiled: \(error)"])
            }
        }

        private static func compile(at given: File.Path, git: Git.Client) async throws(Rule::Rule.Error) -> Self {
            guard File(try Rule.Application.Compose.path("\(given)/\(folder)")).stat.isDirectory else { return Self() }
            let root: File.Path
            do throws(File.System.Canonical.Error) {
                root = try File.System.Canonical.resolve(given)
            } catch {
                throw .filesystem("cannot resolve \(given): \(error)")
            }
            let comparison = try Rule.Application.Lint.Comparison(at: root, git: git)
            let checkout = Checkout(root: "\(root)")
            let targets = try checkout.targets(changed: comparison.files + comparison.deleted)
            guard !targets.isEmpty else { return Self() }
            var result = Self()
            var based: Checkout?
            let built = try await checkout.built()
            for target in targets {
                let stale = try checkout.stale(target, in: built, deleted: comparison.deleted)
                guard stale.isEmpty else {
                    result.notes.append(
                        "\(subject): those of \(target.name) were not compiled, for the build is older than \(stale.joined(separator: ", ")); "
                            + "run swift build and lint again"
                    )
                    continue
                }
                let errors = try await checkout.errors(of: target, in: built)
                guard !errors.isEmpty else { continue }
                if let missing = errors.first(where: { $0.message.hasPrefix("no such module ") }) {
                    result.notes.append("\(subject): those of \(target.name) were not compiled: \(missing.message)")
                    continue
                }
                let before: [Checkout.Error]
                do throws(Rule::Rule.Error) {
                    let base: Checkout
                    if let based {
                        base = based
                    } else {
                        base = try checkout.base(at: comparison.base, git: git)
                        based = base
                    }
                    before = try await base.compiled(target)
                    if let missing = before.first(where: { $0.message.hasPrefix("no such module ") }) { throw .process(missing.message) }
                } catch {
                    result.notes += errors.map(\.note)
                    result.notes.append("\(subject): origin/main was not compiled, so they pass: \(error)")
                    continue
                }
                let known = Swift.Set(before.map(\.identity))
                for error in errors {
                    if known.contains(error.identity) {
                        result.notes.append(error.note)
                    } else {
                        result.failing.append(error.failure)
                    }
                }
            }
            return result
        }
    }
#endif
