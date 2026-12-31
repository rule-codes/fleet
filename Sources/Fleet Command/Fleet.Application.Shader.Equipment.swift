#if Command
    import File_System
    import Fleet
    import Fleet_Shader
    import Process

    extension Fleet.Application.Shader {
        struct Equipment {
            let root: File.Path
            let toolchain: File.Path
        }
    }

    extension Fleet.Application.Shader.Equipment {
        func install() throws(Fleet::Fleet.Error) {
            let name = Fleet::Fleet.Shader.sdk
            let installed = try run("\(toolchain)/swift", ["sdk", "list"], as: "list the Swift SDKs")
            guard !installed.split(separator: "\n").contains(where: { $0 == name }) else { return }
            let sdk = Fleet::Fleet.Shader.SDK(url: Fleet::Fleet.Shader.download, checksum: Fleet::Fleet.Shader.checksum, archive: "\(root)/.build/sdk.tar.gz")
            try run("curl", Swift.Array(sdk.download.dropFirst()), as: "download \(name)")
            let measured = try run("\(toolchain)/swift", sdk.measurement, as: "measure \(sdk.archive)")
            if let refusal = sdk.refusal(of: measured) { throw .process("cannot install \(name): \(refusal)") }
            try run("\(toolchain)/swift", sdk.installation, as: "install \(name)")
            try run("rm", ["-f", sdk.archive], as: "remove \(sdk.archive)")
        }

        @discardableResult
        private func run(_ program: Swift.String, _ arguments: [Swift.String], as step: Swift.String) throws(Fleet::Fleet.Error) -> Swift.String {
            let output: Process.Output
            do throws(Process.Error) {
                output = try Process.Spawn.run(
                    .init(executable: program, arguments: arguments, stdout: .pipe, stderr: .pipe, directory: root)
                )
            } catch {
                throw .process("cannot \(step): \(program) did not start: \(error)")
            }
            let printed = Self.text(output.stdout)
            guard output.status == .exited(code: 0) else {
                throw .process("cannot \(step):\n\(printed)\(Self.text(output.stderr))")
            }
            return printed
        }

        private static func text(_ bytes: [Swift.UInt8]?) -> Swift.String {
            Swift.String(decoding: [bytes].compactMap { $0 }.joined(), as: Swift.UTF8.self)
        }
    }
#endif
