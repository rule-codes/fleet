#if Command
    import Environment
    import File_System
    import Git
    import Git_Client
    import Rule
    import Rule_Source
    import Rule_Source_Policy
    import Rule_Source_Workspace
    import Source_Measurement
    import Source_Report

    extension Rule.Application.Lint {
        struct Setting: Sendable {
            let root: File.Path
            let repository: Rule::Rule.Repository.Slug
            let revision: Swift.String
            let standing: Rule::Rule.Repository.Standing
            let bundle: Rule::Rule.Source.Bundle
            let application: Rule::Rule.Source.Application
            let linter: Rule::Rule.Source.Application.Executable
            let tools: File.Directory?
            let notes: [Swift.String]
            private let git: Git.Client
            private let preparing: Preparing
        }
    }

    extension Rule.Application.Lint.Setting {
        init(
            at root: File.Path,
            origin: Rule::Rule.Repository.Slug,
            revision: Swift.String,
            inventory: Rule::Rule.Inventory,
            roles: Rule::Rule.Roles,
            stated: Swift.String = "",
            git: Git.Client,
            preparing: @escaping Preparing = Rule::Rule.Source.Application.prepare(subject:xcodeApplication:tools:swiftLint:linter:)
        ) throws(Rule::Rule.Error) {
            let (repository, moved) = try Rule::Rule.Repository.present(origin, in: inventory)
            let (inventoried, line) = Rule.Application.Lint.standing(
                of: "\(repository)",
                in: inventory,
                roles: roles,
                stated: stated
            )
            let (standing, upstream) = Rule.Application.Fork.standing(inventoried, of: inventory["\(repository)"], at: "\(root)")
            self.root = root
            self.repository = repository
            self.revision = revision
            self.standing = standing
            self.bundle = try Rule::Rule.Source.Application.bundle(Rule::Rule.Repository.Coordinate.bundle(kind: standing.kind))
            self.application = Rule::Rule.Source.Application(standing: standing)
            self.linter = try Rule::Rule.Source.Application.Executable.running()
            self.tools = Rule::Rule.Source.Application.tools(
                cache: Environment.read("XDG_CACHE_HOME"),
                home: Environment.read("HOME")
            )
            self.notes = [moved, line, upstream].compactMap { $0 }
            self.git = git
            self.preparing = preparing
        }

        typealias Preparing =
            @Sendable (Rule::Rule.Source.Application) -> (
                _ subject: Rule::Rule.Source.Subject,
                _ xcode: Swift.String?,
                _ tools: File.Directory?,
                _ swiftLint: Rule::Rule.Source.Application.Executable,
                _ linter: Rule::Rule.Source.Application.Executable
            ) async throws(Rule::Rule.Error) -> Rule::Rule.Source.Preparation

        typealias Prepared = (subject: Rule::Rule.Source.Subject, preparation: Rule::Rule.Source.Preparation)

        func prepared() async throws(Rule::Rule.Error) -> Prepared {
            let subject = try subject()
            return (subject, try await preparing(application)(subject, nil, tools, .published, linter))
        }

        func subject() throws(Rule::Rule.Error) -> Rule::Rule.Source.Subject {
            try Rule::Rule.Source.Workspace.subject(identity: "\(repository)@\(revision)", root: "\(root)", using: git)
        }

        func mended(
            _ prepared: Prepared,
            paths: [Git.Path],
            only: Swift.Set<Git.Path>?,
            rules: Swift.Set<Swift.String>
        ) async throws(Rule::Rule.Error) -> Rule::Rule.Source.Repaired {
            try await application.mend(
                subject: prepared.subject,
                bundle: bundle,
                paths: paths,
                only: only,
                rules: rules,
                preparation: prepared.preparation
            )
        }

        func repaired(_ prepared: Prepared, only: Swift.Set<Git.Path>?) async throws(Rule::Rule.Error) -> Rule::Rule.Source.Repaired {
            try await application.repair(subject: prepared.subject, bundle: bundle, only: only, preparation: prepared.preparation)
        }

        func measured(_ prepared: Prepared, only: Swift.Set<Git.Path>?) async throws(Rule::Rule.Error) -> Rule::Rule.Source.Report {
            try await application.measure(subject: prepared.subject, bundle: bundle, only: only, preparation: prepared.preparation)
        }

        func overruns(
            _ report: Rule::Rule.Source.Report,
            _ prepared: Prepared,
            keeping: Swift.Bool
        ) async throws(Rule::Rule.Error) -> (failing: [Swift.String], notes: [Swift.String]) {
            let measurer = Rule::Rule.Source.Application.measurer(of: prepared.preparation, bundle: bundle)
            let counts = Rule::Rule.CI.Command.Source.Ratchet.counts(report)
            Rule::Rule.CI.Command.Source.Record.keep(counts, of: repository, at: revision, measurer: measurer, in: keeping ? tools : nil)
            return try await Rule::Rule.CI.Command.Source.Baseline.overruns(
                repository: repository,
                revision: revision,
                head: "\(root)",
                counts: counts,
                bundle: bundle,
                measurer: measurer,
                xcodeApplication: nil,
                tools: tools,
                linter: linter,
                standing: standing
            )
        }

        func rules(for kinds: [Rule::Rule.Source.Kind], brief: Swift.Bool = false) async throws(Rule::Rule.Error) -> Swift.String {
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
