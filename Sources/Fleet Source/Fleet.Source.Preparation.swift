#if Command
    package import File_System
    package import JSON
    import Product_Macro
    package import Fleet
    package import Source_Profile
    package import Version

    extension Fleet.Source {
        @Memberwise
        package struct Preparation: Sendable {
            package let policyRevision: Version.Opaque
            package let binding: Binding
            package let format: Format
            package let lint: Installation
            package let linter: Installation
            package let directory: File.Directory
            package let profiles: [Swift.String: Fleet::Fleet.Source.Profile.Digest]
            package let verifiedProfiles: [Swift.String]
        }
    }

    extension Fleet.Source.Preparation {
        func location(of name: Swift.String) -> File.Path {
            do throws(File.Path.Component.Error) {
                return directory[file: try File.Path.Component(name)].path
            } catch {
                return directory[file: File.Path.Component(unchecked: name)].path
            }
        }
    }

    extension Fleet.Source.Preparation {
        package static let schema = 7
    }

    extension Fleet.Source.Preparation: JSON.Coded {
        package static var coder: Coder { Coder() }
    }

    extension Fleet.Source.Preparation.Tool.Origin: JSON.Coded {
        package static var coder: Coder { Coder() }
    }

    extension Fleet.Source.Preparation.Tool.Coder {
        package typealias Input = JSON.Span.Stream
        package typealias Output = Fleet.Source.Preparation.Tool
        package typealias Failure = JSON.Error

        package var shape: JSON.Shape { object.shape }

        package func parse(_ input: inout JSON.Span.Stream) throws(JSON.Error) -> Fleet.Source.Preparation.Tool {
            let (origin, digest) = try object.parse(&input)
            return Fleet.Source.Preparation.Tool(origin: origin, digest: digest)
        }

        package func serialize(
            _ output: borrowing Fleet.Source.Preparation.Tool,
            into buffer: inout Buffer
        ) throws(JSON.Error) {
            try object.serialize((output.origin, output.digest), into: &buffer)
        }
    }
#endif
