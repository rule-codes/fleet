#if Command
    import Git
    import Path

    extension Fleet.Source.Engine.Driver {
        package static func format(process: Fleet::Fleet.Source.Engine.Process) -> Self {
            let id = Fleet::Fleet.Source.Engine.ID("swift-format")
            return Self(
                id: id,
                measure: { subject, profile in
                    let files = sourceSwiftFormatFiles(subject)
                    let result = await process.run(
                        profile.executable,
                        ["lint", "--strict", "--configuration", profile.configuration.path.description] + files,
                        subject.root,
                        profile.environment
                    )
                    return Fleet::Fleet.Source.Measurement.format(
                        engine: id,
                        subject: subject,
                        rules: profile.rules,
                        status: result.status,
                        output: result.output,
                        diagnostics: result.diagnostics
                    )
                },
                repair: { subject, profile in
                    let files = sourceSwiftFormatFiles(subject)
                    let lint = await process.run(
                        profile.executable,
                        ["lint", "--strict", "--configuration", profile.configuration.path.description] + files,
                        subject.root,
                        profile.environment
                    )
                    let measurement = Fleet::Fleet.Source.Measurement.format(
                        engine: id,
                        subject: subject,
                        rules: profile.rules,
                        status: lint.status,
                        output: lint.output,
                        diagnostics: lint.diagnostics
                    )
                    guard case .findings(let findings) = measurement.verdict else {
                        return .init(edits: [])
                    }
                    var edits: [Fleet::Fleet.Source.Repair.Proposal.Edit] = []
                    var refusals: [Fleet::Fleet.Source.Reason] = []
                    let found = Set(findings.map(\.diagnostic.location.file.id))
                    for artifact in subject.artifacts where artifact.kind == .swift {
                        let file = sourceSwiftFormatFile(artifact.path, in: subject)
                        guard found.contains(file) else { continue }
                        let repair = await process.run(
                            profile.executable,
                            ["format", "--configuration", profile.configuration.path.description, file],
                            subject.root,
                            profile.environment
                        )
                        guard repair.status == 0, repair.diagnostics.isEmpty else {
                            refusals.append(
                                .init(
                                    code: "repair-engine-status",
                                    detail: "status \(repair.status)" + (repair.diagnostics.isEmpty ? "" : "; stderr: \(repair.diagnostics)")
                                )
                            )
                            continue
                        }
                        edits.append(
                            .init(
                                path: file,
                                expected: artifact.digest.hex,
                                replacement: Array(repair.output.utf8)
                            )
                        )
                    }
                    return .init(edits: edits, refusals: refusals)
                }
            )
        }
    }

    internal func sourceSwiftFormatFiles(_ subject: Fleet::Fleet.Source.Subject) -> [Swift.String] {
        subject.paths(of: .swift).map { sourceSwiftFormatFile($0, in: subject) }.sorted()
    }

    private func sourceSwiftFormatFile(_ path: Git.Path, in subject: Fleet::Fleet.Source.Subject) -> Swift.String {
        (subject.root.hasSuffix("/") ? subject.root : subject.root + "/") + path.description
    }
#endif
