#if Command
    package import File_System
    package import Git
    package import Git_Client
    package import Fleet

    extension Fleet.Application.Lint {
        package struct Counted: Sendable, Equatable {
            package var failing: [Swift.String] = []
            package var notes: [Swift.String] = []
        }
    }

    extension Fleet.Application.Lint.Counted {
        static var subject: Swift.String { "rule codes lint: hand-written allocation counts" }

        static var folder: Swift.String { "Tests/Allocations" }

        package static func measure(at root: File.Path, git: Git.Client) async -> Fleet.Application.Lint.Counted {
            do throws(Fleet::Fleet.Error) {
                return try await compile(at: root, git: git)
            } catch {
                return Self(notes: ["\(subject): nothing was compiled: \(error)"])
            }
        }

        private static func compile(at given: File.Path, git: Git.Client) async throws(Fleet::Fleet.Error) -> Self {
            guard File(try Fleet.Application.Compose.path("\(given)/\(folder)")).stat.isDirectory else { return Self() }
            let root = try Fleet.Application.Compose.canonical(given)
            let comparison = try Fleet.Application.Lint.Comparison(at: root, git: git)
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
                var errors = try await checkout.errors(of: target, in: built)
                if !errors.isEmpty, try checkout.declaresTraits() { errors = try await checkout.compiled(target) }
                guard !errors.isEmpty else { continue }
                if let missing = errors.first(where: { $0.message.hasPrefix("no such module ") }) {
                    result.notes.append("\(subject): those of \(target.name) were not compiled: \(missing.message)")
                    continue
                }
                let before: [Checkout.Error]
                do throws(Fleet::Fleet.Error) {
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
