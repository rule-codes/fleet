#if Command
    import File_System
    import Fleet
    import Git
    import Process
    import Source_Measurement
    import Source_Repair
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Source

    @Suite(.tested, .hang)
    struct `Fleet.Source.Application.files Tests` {
        typealias Disk = Fleet.Source.Repair.Disk

        static func bytes(_ text: Swift.String) -> [Swift.UInt8] { Swift.Array(text.utf8) }

        static func code<Value>(_ result: Result<Value, Fleet.Source.Reason>) -> Swift.String? {
            if case .failure(let reason) = result { reason.code } else { nil }
        }

        static func detail<Value>(_ result: Result<Value, Fleet.Source.Reason>) -> Swift.String {
            if case .failure(let reason) = result { reason.detail } else { "" }
        }

        @Test
        func `a file is written with its folders, read, moved into new folders and deleted`() throws {
            let folder = try Folder()
            let disk = Fleet.Source.Application.files(root: folder.path)
            #expect(!disk.exists("a/b.swift"))
            try disk.write("a/b.swift", Self.bytes("text")).get()
            #expect(disk.exists("a/b.swift"))
            #expect(try disk.read("a/b.swift").get() == Self.bytes("text"))
            try disk.move("a/b.swift", "c/d/e.swift").get()
            #expect(!disk.exists("a/b.swift") && folder.text("c/d/e.swift") == "text")
            try disk.delete("c/d/e.swift").get()
            #expect(!disk.exists("c/d/e.swift"))
        }

        @Test(arguments: ["", "/a.swift", "a/../../b.swift"])
        func `a path that leaves the folder is refused by each operation`(path: Swift.String) throws {
            let folder = try Folder()
            try folder.write("", to: "here.swift")
            let disk = Fleet.Source.Application.files(root: folder.path)
            #expect(!disk.exists(path))
            #expect(disk.read(path) == .failure(.init(code: "path-escape", detail: path)))
            #expect(Self.code(disk.write(path, [])) == "path-escape")
            #expect(Self.code(disk.move(path, "there.swift")) == "path-escape")
            #expect(Self.code(disk.move("here.swift", path)) == "path-escape")
            #expect(Self.code(disk.delete(path)) == "path-escape")
            #expect(folder.text("here.swift")?.isEmpty == true)
        }

        @Test
        func `what is no path is refused, in the name and in the root`() throws {
            let folder = try Folder()
            #expect(Self.code(Fleet.Source.Application.files(root: folder.path).read("a\u{0}b")) == "invalid-path")
            #expect(Self.code(Fleet.Source.Application.files(root: "").read("a")) == "invalid-path")
        }

        @Test
        func `an operation that the file system refuses says which one, on which file`() throws {
            let folder = try Folder()
            try folder.write("", to: "file")
            try folder.write("", to: "folder/file")
            let disk = Fleet.Source.Application.files(root: folder.path)
            #expect(Self.code(disk.read("none")) == "read" && Self.detail(disk.read("none")).hasPrefix("none: "))
            #expect(Self.code(disk.write("file/below", [])) == "write" && Self.detail(disk.write("file/below", [])).hasPrefix("file/below: "))
            #expect(Self.code(disk.write("folder", [])) == "write" && Self.detail(disk.write("folder", [])).hasPrefix("folder: "))
            #expect(Self.code(disk.move("file", "file/below")) == "move" && Self.detail(disk.move("file", "file/below")).hasPrefix("file/below: "))
            #expect(Self.code(disk.move("none", "other")) == "move" && Self.detail(disk.move("none", "other")).hasPrefix("none: "))
            #expect(Self.code(disk.delete("none")) == "delete" && Self.detail(disk.delete("none")).hasPrefix("none: "))
        }

        @Test
        func `a file staged as nothing is taken away, and one that is not there is no error`() async throws {
            let folder = try Folder()
            let disk = Fleet.Source.Application.files(root: folder.path)
            try Fleet.Source.Application.stage(Self.bytes("text"), at: "a.swift", in: disk)
            #expect(folder.text("a.swift") == "text")
            try Fleet.Source.Application.stage(nil, at: "a.swift", in: disk)
            try Fleet.Source.Application.stage(nil, at: "a.swift", in: disk)
            #expect(try folder.names.isEmpty)
            try folder.write("", to: "taken")
            let message = await Folder.message { () throws(Fleet.Error) in try Fleet.Source.Application.stage([], at: "taken/a.swift", in: disk) }
            #expect(message.hasPrefix("cannot stage taken/a.swift: write: taken/a.swift: "))
        }

        #if !os(Windows)
            static func run(
                _ script: Swift.String,
                in directory: Swift.String = "/",
                environment: [Swift.String: Swift.String] = [:]
            ) async -> (
                status: Swift.Int32, output: Swift.String, diagnostics: Swift.String
            ) {
                let result = await Fleet.Source.Application().process.run("/bin/sh", ["-c", script], directory, environment)
                return (result.status, result.output, result.diagnostics)
            }

            @Test
            func `a tool runs in its folder with its environment, and says its status and what it wrote`() async throws {
                let folder = try Folder()
                #expect(await Self.run("pwd; echo wrong >&2; exit 3", in: folder.path) == (3, "\(folder.path)\n", "wrong\n"))
                #expect(await Self.run("echo $STATED$HOME", environment: ["STATED": "yes"]) == (0, "yes\n", ""))
                #expect(await Self.run("echo ${PATH:+inherited}") == (0, "inherited\n", ""))
                #expect(await Self.run("kill -TERM $$").status == 143)
            }

            @Test
            func `a tool that is not there, or has no folder to run in, did not run`() async {
                let process = Fleet.Source.Application().process
                let absent = await process.run("/no/such/tool", [], "/", [:])
                #expect(absent.status == 127 && absent.diagnostics.hasPrefix("cannot execute /no/such/tool: "))
                let nowhere = await process.run("/bin/sh", ["-c", "exit 0"], "", [:])
                #expect(nowhere.status == 127 && nowhere.diagnostics.hasPrefix("cannot execute /bin/sh: "))
            }
        #endif

        @Test
        func `a stopped tool has the status of its signal, as in a shell`() {
            #expect(Fleet.Source.Application.status(.stopped(signal: 19)) == 147)
            #expect(Fleet.Source.Application.status(.exited(code: 2)) == 2)
        }

        @Test
        func `output that was not captured is empty`() {
            #expect(Fleet.Source.Application.text(captured: nil).isEmpty)
        }

        @Test
        func `a file is named under its folder, and one outside it is not`() {
            typealias Application = Fleet.Source.Application
            #expect(Application.prefix(of: "/w") == "/w/" && Application.prefix(of: "/w/") == "/w/")
            #expect(Application.relative("/w/a", to: "/w/") == "a" && Application.relative("/x/a", to: "/w/") == "/x/a")
            #expect(Application.path(of: "/w/a", under: "/w/") == "a")
            #expect(Application.path(of: "/x/a", under: "/w/") == nil)
            #expect(Application.path(of: "/w/../a", under: "/w/") == nil)
        }
    }
#endif
