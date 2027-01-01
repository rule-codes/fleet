#if Command
    import Environment
    import File_System
    import Git
    import Git_Client
    import Fleet
    import Fleet_Source
    import Fleet_Source_Policy
    import Fleet_Source_Workspace
    import Lint_Check
    import Lint_Check_Report

    extension Fleet.Application.Lint {
        struct Setting: Sendable {
            let root: File.Path
            let repository: Fleet::Fleet.Repository.Slug
            let revision: Swift.String
            let standing: Fleet::Fleet.Repository.Standing
            let bundle: Fleet::Fleet.Source.Bundle
            let application: Fleet::Fleet.Source.Application
            let linter: Fleet::Fleet.Source.Application.Executable
            let tools: File.Directory?
            let notes: [Swift.String]
            private let git: Git.Client
            private let preparing: Preparing
        }
    }

    extension Fleet.Application.Lint.Setting {
        init(
            at root: File.Path,
            origin: Fleet::Fleet.Repository.Slug,
            revision: Swift.String,
            inventory: Fleet::Fleet.Inventory,
            roles: Fleet::Fleet.Roles,
            stated: Swift.String = "",
            git: Git.Client,
            preparing: @escaping Preparing = Fleet::Fleet.Source.Application.prepare(subject:xcodeApplication:tools:swiftLint:linter:)
        ) throws(Fleet::Fleet.Error) {
            let (repository, moved) = try Fleet::Fleet.Repository.present(origin, in: inventory)
            let (inventoried, line) = Fleet.Application.Lint.standing(
                of: "\(repository)",
                in: inventory,
                roles: roles,
                stated: stated
            )
            let (standing, upstream) = Fleet.Application.Fork.standing(inventoried, of: inventory["\(repository)"], at: "\(root)")
            self.root = root
            self.repository = repository
            self.revision = revision
            self.standing = standing
            self.bundle = try Fleet::Fleet.Source.Application.bundle(Fleet::Fleet.Repository.Coordinate.bundle(kind: standing.kind))
            self.application = Fleet::Fleet.Source.Application(standing: standing)
            self.linter = try Fleet::Fleet.Source.Application.Executable.running()
            self.tools = Fleet::Fleet.Source.Application.tools(
                cache: Environment.read("XDG_CACHE_HOME"),
                home: Environment.read("HOME")
            )
            self.notes = [moved, line, upstream].compactMap { $0 }
            self.git = git
            self.preparing = preparing
        }

        typealias Preparing =
            @Sendable (Fleet::Fleet.Source.Application) -> (
                _ subject: Lint_Place::Lint.Check.Subject,
                _ xcode: Swift.String?,
                _ tools: File.Directory?,
                _ swiftLint: Fleet::Fleet.Source.Application.Executable,
                _ linter: Fleet::Fleet.Source.Application.Executable
            ) async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Source.Preparation

        typealias Prepared = (subject: Lint_Place::Lint.Check.Subject, preparation: Fleet::Fleet.Source.Preparation)

        func prepared() async throws(Fleet::Fleet.Error) -> Prepared {
            let subject = try subject()
            return (subject, try await preparing(application)(subject, nil, tools, .published, linter))
        }

        func subject() throws(Fleet::Fleet.Error) -> Lint_Place::Lint.Check.Subject {
            try Fleet::Fleet.Source.Workspace.subject(identity: "\(repository)@\(revision)", root: "\(root)", using: git)
        }

        func mended(
            _ prepared: Prepared,
            paths: [Git.Path],
            only: Swift.Set<Git.Path>?,
            rules: Swift.Set<Swift.String>
        ) async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Source.Repaired {
            try await application.mend(
                subject: prepared.subject,
                bundle: bundle,
                paths: paths,
                only: only,
                rules: rules,
                preparation: prepared.preparation
            )
        }

        func repaired(_ prepared: Prepared, only: Swift.Set<Git.Path>?) async throws(Fleet::Fleet.Error) -> Fleet::Fleet.Source.Repaired {
            try await application.repair(subject: prepared.subject, bundle: bundle, only: only, preparation: prepared.preparation)
        }

        func measured(_ prepared: Prepared, only: Swift.Set<Git.Path>?) async throws(Fleet::Fleet.Error) -> Lint_Place::Lint.Check.Report {
            try await application.measure(subject: prepared.subject, bundle: bundle, only: only, preparation: prepared.preparation)
        }

        func overruns(
            _ report: Lint_Place::Lint.Check.Report,
            _ prepared: Prepared,
            keeping: Swift.Bool
        ) async throws(Fleet::Fleet.Error) -> (failing: [Swift.String], notes: [Swift.String]) {
            let measurer = Fleet::Fleet.Source.Application.measurer(of: prepared.preparation, bundle: bundle)
            let counts = Fleet::Fleet.CI.Command.Source.Ratchet.counts(report)
            let top = try Fleet.Application.Lint.read(root) { () throws(Git.Client.Error) in try git.top(at: root) }
            let folder = Swift.String(Fleet.Application.Lint.folder(of: "\(root)", in: top).dropLast())
            Fleet::Fleet.CI.Command.Source.Record.keep(counts, of: repository, under: folder, at: revision, measurer: measurer, in: keeping ? tools : nil)
            return try await Fleet::Fleet.CI.Command.Source.Baseline.overruns(
                repository: repository,
                folder: folder,
                revision: revision,
                head: "\(root)",
                counts: counts,
                measurer: measurer,
                tools: tools,
                measuring: Fleet::Fleet.CI.Command.Source.Baseline.measuring(
                    repository,
                    bundle: bundle,
                    xcodeApplication: nil,
                    tools: tools,
                    linter: linter,
                    standing: standing,
                    preparing: preparing
                )
            )
        }

        func rules(for kinds: [Fleet::Fleet.Source.Kind], brief: Swift.Bool = false) async throws(Fleet::Fleet.Error) -> Swift.String {
            let (subject, preparation) = try await prepared()
            return try await application.rules(
                subject: subject,
                bundle: bundle,
                kinds: kinds,
                brief: brief,
                preparation: preparation
            )
        }
    }
#endif
