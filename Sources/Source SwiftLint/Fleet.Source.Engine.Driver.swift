#if Command
    import Git
    import Path

    extension Fleet.Source.Engine.Driver {
        package static func lint(process: Fleet::Fleet.Source.Engine.Process) -> Self {
            let id = Fleet::Fleet.Source.Engine.ID("swiftlint")
            return Self(
                id: id,
                measure: { subject, profile in
                    let files = sourceSwiftLintFiles(subject)
                    let arguments =
                        [
                            "lint",
                            "--reporter", "json",
                            "--quiet",
                            "--no-cache",
                            "--silence-deprecation-warnings",
                            "--config", profile.configuration.path.description,
                        ]
                        + profile.rules.flatMap { ["--only-rule", $0.token] }
                        + files
                    let result = await process.run(
                        profile.executable,
                        arguments,
                        subject.root,
                        profile.environment
                    )
                    return Fleet::Fleet.Source.Measurement.lint(
                        engine: id,
                        subject: subject,
                        rules: profile.rules,
                        status: result.status,
                        output: result.output,
                        diagnostics: result.diagnostics
                    )
                },
                repair: { _, _ in
                    .init(
                        edits: [],
                        refusals: [
                            .init(code: "unsupported", detail: "swiftlint proposal unavailable")
                        ]
                    )
                }
            )
        }
    }

    internal func sourceSwiftLintFiles(_ subject: Fleet::Fleet.Source.Subject) -> [Swift.String] {
        subject.paths(of: .swift).map { file in
            if subject.root.hasSuffix("/") { return subject.root + file.description }
            return subject.root + "/" + file.description
        }.sorted()
    }
#endif
