#if Command
    import File_System
    import Fleet
    import Source_Profile
    import Testing

    @testable import Fleet_Source

    final class Folder: Swift.Sendable {
        let path = Fixture.resolvedTemporaryPath("source-\(Fixture.uniqueName())")

        init() throws { try Fixture.createDirectory(path) }

        deinit { Fixture.discard(path) }

        var directory: File.Directory { File.Directory("\(path)") }

        var names: [Swift.String] {
            get throws { try Fixture.contents(ofDirectory: path).sorted() }
        }

        @discardableResult
        func write(_ text: Swift.String, to name: Swift.String, posix: Swift.Int = 0o644) throws -> Swift.String {
            let file = Fixture.join(path, name)
            try Fixture.createDirectory(Fixture.parent(of: file))
            try Fixture.write(text, toFile: file)
            try Fixture.setPermissions(file, posix: posix)
            return file
        }

        func text(_ name: Swift.String) -> Swift.String? {
            Fixture.readBytesIfPresent(Fixture.join(path, name)).map { Swift.String(decoding: $0, as: Swift.UTF8.self) }
        }

        func digest(_ text: Swift.String) throws -> Fleet.Source.Profile.Digest {
            try Fleet.Source.Application.hash(file: "\(write(text, to: "digest of/\(Fixture.uniqueName())"))")
        }

        static func message(_ body: () async throws(Fleet.Error) -> Swift.Void) async -> Swift.String {
            do throws(Fleet.Error) { try await body() } catch { return error.description }
            return "nothing was thrown"
        }
    }
#endif
