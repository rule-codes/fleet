#if Command
    package import Command
    import Console
    import Environment
    import File_System
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Shader
    import Shader_Compiler
    import Shader_Compiler_Package

    extension Fleet.Application {
        package struct Shader: Sendable, Command::Command.`Protocol` {
            package var check: Swift.Bool

            package init(check: Swift.Bool = false) {
                self.check = check
            }
        }
    }

    extension Fleet.Application.Shader {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "shader",
                abstract: "Write the package's kernels in a GPU's language.",
                discussion: """
                    Run it in a package directory. Every Swift file of Sources whose first line is \
                    "// rule shader: target, constant, condition", or "// rule shader (WGSL): ..." \
                    for WGSL, is written again: the target is compiled to WebAssembly with the swift.org \
                    release Fleet::Fleet.Shader names (whose WebAssembly SDK is installed where it is missing), and its kernels are written in the file's language \
                    into the constant: Metal's shading language as one text, or WGSL as a module for each \
                    kernel by name. --check writes \
                    nothing. The exit status is 0 when every file is written or fresh, 1 when a checked \
                    file is stale, 2 when a file could not be made.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Flag(
                    \.check,
                    name: .long(.literal("check")),
                    help: .init(abstract: "Say whether the files are fresh, and write nothing.")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            let code: Swift.Int32
            do throws(Fleet::Fleet.Error) {
                code = try outcome()
            } catch {
                Console.Output.error("rule codes shader: \(error)\n")
                code = 2
            }
            Process.Exit.normal(code)
        }

        private static func toolchain() throws(Fleet::Fleet.Error) -> Swift.String {
            guard let home = Environment.read("HOME") else { throw .configuration("HOME is not set") }
            let name = "swift-\(Fleet::Fleet.Shader.release)-RELEASE"
            let installed = "\(home)/Library/Developer/Toolchains/\(name).xctoolchain/usr/bin"
            if File(try Fleet.Application.Compose.path("\(installed)/swift")).stat.isFile { return installed }
            for directory in (Environment.read("PATH") ?? "").split(separator: ":") {
                let swift = "\(directory)/swift"
                guard File(try Fleet.Application.Compose.path(swift)).stat.isFile else { continue }
                return Fleet.Application.Sweep.Heads.directory(of: "\(try Fleet.Application.Rename.resolved(swift))")
            }
            throw .configuration("no toolchain of \(name): neither \(installed) nor a swift on the PATH")
        }

        private typealias Kernels = Shader_Compiler::Shader.Compiler.Package

        private static func kernels<Value>(_ body: () throws(Kernels.Error) -> Value) throws(Fleet::Fleet.Error) -> Value {
            do throws(Kernels.Error) {
                return try body()
            } catch {
                throw .configuration("\(error)")
            }
        }

        private func outcome() throws(Fleet::Fleet.Error) -> Swift.Int32 {
            let root = try Fleet.Application.Rename.resolved(".")
            guard File.Directory(root)[file: File.Path.Component(unchecked: "Package.swift")].stat.isFile else {
                throw .configuration("run it in a package directory; \(root) has no Package.swift")
            }
            let toolchain = try Fleet.Application.Compose.path(try Self.toolchain())
            let package = Kernels(root: root, toolchain: toolchain, sdk: Fleet::Fleet.Shader.sdk)
            let sources = try Self.kernels { () throws(Kernels.Error) in try package.sources() }
            guard !sources.isEmpty else {
                throw .configuration("no file of Sources begins with \"// rule shader:\"")
            }
            try Equipment(root: root, toolchain: toolchain).install()
            let generated = try Self.kernels { () throws(Kernels.Error) in try package.generated(sources) }
            for file in generated where !file.fresh && !check {
                try Self.kernels { () throws(Kernels.Error) in try package.write(file) }
            }
            for file in generated {
                print("\(file.path): \(file.fresh ? "fresh" : check ? "stale" : "written")")
            }
            return check && !generated.allSatisfy(\.fresh) ? 1 : 0
        }
    }
#endif
