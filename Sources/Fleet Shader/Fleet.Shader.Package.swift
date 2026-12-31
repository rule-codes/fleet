#if Command
    import Byte
    package import File_System
    import Git
    import Git_Client
    import Process
    import Product_Macro
    package import Fleet
    import Shader_Compiler
    import W3C_WebAssembly
    internal import Package

    extension Fleet.Shader {
        @Memberwise
        package struct Package: Sendable {
            package var root: File.Path
            package var toolchain: Swift.String
            package var fetcher: Swift.String
        }
    }

    extension Fleet.Shader.Package {
        package func generated() throws(Fleet.Error) -> [Fleet.Shader.Generated] {
            let paths: [Swift.String]
            do throws(Git.Client.Error) {
                paths = try Git.Client().paths(at: root)
            } catch {
                throw .repository("cannot list the files of \(root): \(error)")
            }
            var modules: [Swift.String: W3C.WebAssembly.Module] = [:]
            var equipped = false
            var generated: [Fleet.Shader.Generated] = []
            for tracked in paths.sorted().compactMap(Git.Path.init(rawValue:)) {
                let path = tracked.description
                guard path.hasPrefix("Sources/"), path.hasSuffix(".swift") else { continue }
                guard File(try self.path(path)).stat.isFile else { continue }
                let current = Swift.String(decoding: try bytes(at: path), as: Swift.UTF8.self)
                guard let file = Shader_Compiler::Shader.Compiler.File(reading: current) else { continue }
                let module: W3C.WebAssembly.Module
                if let known = modules[file.target] {
                    module = known
                } else {
                    if !equipped {
                        try equip()
                        equipped = true
                    }
                    module = try self.module(of: file.target)
                    modules[file.target] = module
                }
                generated.append(.init(path: tracked, current: current, wanted: try contents(of: file, from: module)))
            }
            return generated
        }

        package func write(_ generated: Fleet.Shader.Generated) throws(Fleet.Error) {
            let path = try path(generated.path.description)
            let bytes = Swift.Array(generated.wanted.utf8).map(Byte.init(bitPattern:))
            do throws(File.System.Write.Atomic.Error) {
                try File(path).write.atomic(contentsOf: bytes)
            } catch {
                throw .filesystem("cannot write \(generated.path): \(error)")
            }
        }

        private func contents(of file: Shader_Compiler::Shader.Compiler.File, from module: W3C.WebAssembly.Module) throws(Fleet.Error) -> Swift.String {
            do throws(Shader_Compiler::Shader.Compiler.Error) {
                switch file.language {
                case .metal: return file.contents(try Shader_Compiler::Shader.Compiler.metal(module).text)
                case .wgsl: return file.contents(try Shader_Compiler::Shader.Compiler.wgsl(module).mapValues(\.text))
                }
            } catch {
                throw .configuration("\(file.target) has no text in \(file.language): \(error)")
            }
        }

        private func equip() throws(Fleet.Error) {
            let installed = try run("\(toolchain)/swift", ["sdk", "list"], as: "list the Swift SDKs")
            guard !installed.split(separator: "\n").contains(where: { $0 == Fleet.Shader.sdk }) else { return }
            let sdk = Fleet.SDK(url: Fleet.Shader.download, checksum: Fleet.Shader.checksum, archive: "\(root)/.build/sdk.tar.gz")
            try run(fetcher, Swift.Array(sdk.download.dropFirst()), as: "download \(Fleet.Shader.sdk)")
            let measured = try run("\(toolchain)/swift", sdk.measurement, as: "measure \(sdk.archive)")
            if let refusal = sdk.refusal(of: measured) { throw .process("cannot install \(Fleet.Shader.sdk): \(refusal)") }
            try run("\(toolchain)/swift", sdk.installation, as: "install \(Fleet.Shader.sdk)")
            try run("rm", ["-f", sdk.archive], as: "remove \(sdk.archive)")
        }

        private func module(of target: Swift.String) throws(Fleet.Error) -> W3C.WebAssembly.Module {
            let build = "\(root)/.build/wasm32-unknown-wasip1/release"
            try run(
                "\(toolchain)/swift",
                [
                    "build", "--swift-sdk", Fleet.Shader.sdk, "--build-system", "native",
                    "-c", "release", "--target", target, "-Xswiftc", "-Ounchecked", "-Xswiftc", "-DSHADER",
                    "-Xswiftc", "-Wwarning", "-Xswiftc", "StrictMemorySafety",
                    "-Xswiftc", "-Xfrontend", "-Xswiftc", "-disable-stack-protector",
                    "-Xswiftc", "-Xllvm", "-Xswiftc", "-sink-common-insts=false", "-Xswiftc", "-Xllvm", "-Xswiftc", "-hoist-common-insts=false",
                    "-Xswiftc", "-Xllvm", "-Xswiftc", "-enable-tail-merge=false",
                ],
                as: "compile \(target)"
            )
            let own = "\(build)/\(Package::Package.Module(of: target).name).build/"
            let found = try run("/usr/bin/find", [build, "-name", "*.o", "-type", "f"], as: "list \(build)")
            let objects = found.split(separator: "\n").map(Swift.String.init).sorted()
            let linked = "\(build)/shader.wasm"
            try run(
                "\(toolchain)/wasm-ld",
                ["--no-entry", "--gc-sections", "--allow-undefined", "--strip-debug"] + objects.filter { $0.hasPrefix(own) }
                    + ["--start-lib"] + objects.filter { !$0.hasPrefix(own) } + ["--end-lib", "-o", linked],
                as: "link \(target)"
            )
            let binary = try bytes(at: ".build/wasm32-unknown-wasip1/release/shader.wasm")
            do throws(W3C.WebAssembly.Error) {
                return try .parse(binary)
            } catch {
                throw .configuration("\(target) did not link to a module: \(error)")
            }
        }

        private func path(_ relative: Swift.String) throws(Fleet.Error) -> File.Path {
            let whole: Swift.String = "\(root)/" + relative
            do throws(File.Path.Error) {
                return try File.Path(whole)
            } catch {
                throw .filesystem("\(relative) is not a path: \(error)")
            }
        }

        private func bytes(at relative: Swift.String) throws(Fleet.Error) -> [Byte] {
            let path = try path(relative)
            do throws(Either<File.System.Read.Full.Error, Never>) {
                return try File(path).read.full { view in
                    var storage: [Byte] = []
                    storage.reserveCapacity(view.count)
                    for index in view.indices { storage.append(view[index]) }
                    return storage
                }
            } catch {
                throw .filesystem("cannot read \(relative): \(error)")
            }
        }

        @discardableResult
        private func run(_ program: Swift.String, _ arguments: [Swift.String], as step: Swift.String) throws(Fleet.Error) -> Swift.String {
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
