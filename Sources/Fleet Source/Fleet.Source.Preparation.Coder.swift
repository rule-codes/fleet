#if Command
    internal import File_System
    package import JSON
    internal import JSON_Version
    package import Fleet
    package import Source_Profile
    package import Version

    extension Fleet.Source.Preparation {
        package struct Coder: JSON.Coding {
            package let object = JSON.Object(
                JSON.Member("schema", JSON.Number<Swift.Int>()),
                JSON.Member("policyRevision", Version.Opaque.coder),
                JSON.Member("binding", Fleet.Source.Preparation.Binding.coder),
                JSON.Member("swiftFormatExecutable", JSON.String()),
                JSON.Member("swiftFormatTool", Fleet::Fleet.Source.Profile.Digest.coder),
                JSON.Member("swiftFormatXcodeBuild", JSON.Optional(JSON.String())),
                JSON.Member("swiftLintExecutable", JSON.String()),
                JSON.Member("swiftLint", Fleet.Source.Preparation.Tool.coder),
                JSON.Member("linterExecutable", JSON.String()),
                JSON.Member("linter", Fleet.Source.Preparation.Tool.coder),
                JSON.Member("directory", JSON.String()),
                JSON.Member("profiles", JSON.Dictionary(Fleet::Fleet.Source.Profile.Digest.coder)),
                JSON.Member("verifiedProfiles", JSON.Array(JSON.String()))
            )

            package init() {}
        }
    }

    extension Fleet.Source.Preparation.Coder {
        package typealias Input = JSON.Span.Stream
        package typealias Output = Fleet.Source.Preparation
        package typealias Failure = JSON.Error

        package var shape: JSON.Shape { object.shape }

        package func parse(_ input: inout JSON.Span.Stream) throws(JSON.Error) -> Fleet.Source.Preparation {
            let output = try object.parse(&input)
            guard output.0 == Fleet.Source.Preparation.schema else {
                throw .typeMismatch(
                    expected: "source preparation schema \(Fleet.Source.Preparation.schema)",
                    got: "other schema"
                )
            }
            let directory: File.Directory
            do throws(File.Path.Error) {
                directory = try File.Directory(validating: output.10)
            } catch {
                throw .typeMismatch(expected: "source preparation directory", got: "invalid path")
            }
            return Fleet.Source.Preparation(
                policyRevision: output.1,
                binding: output.2,
                format: .init(executable: output.3, tool: output.4, xcode: output.5),
                lint: .init(executable: output.6, tool: output.7),
                linter: .init(executable: output.8, tool: output.9),
                directory: directory,
                profiles: output.11,
                verifiedProfiles: output.12
            )
        }

        package func serialize(
            _ output: borrowing Fleet.Source.Preparation,
            into buffer: inout Buffer
        ) throws(JSON.Error) {
            let preparation = copy output
            try object.serialize(
                (
                    Fleet.Source.Preparation.schema,
                    preparation.policyRevision,
                    preparation.binding,
                    preparation.format.executable,
                    preparation.format.tool,
                    preparation.format.xcode,
                    preparation.lint.executable,
                    preparation.lint.tool,
                    preparation.linter.executable,
                    preparation.linter.tool,
                    preparation.directory.path.string,
                    preparation.profiles,
                    preparation.verifiedProfiles
                ),
                into: &buffer
            )
        }
    }
#endif
