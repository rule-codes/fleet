#if Command && !os(Windows)
    import Byte
    import File_System
    import Git
    import Git_Client
    import Path
    import Fleet
    import Fleet_Guard
    import Fleet_Hook
    import Fleet_Shell
    import Fleet_Shell_Test_Support
    import Testing

    extension Fleet.Guard.Placement {
        @Suite struct Test {
            private static func root(_ path: Swift.String) -> Swift.String? { path.hasPrefix("/r/") ? "/r" : nil }

            @Test func `an ignored path in a repository is refused`() {
                #expect(Fleet.Guard.Placement.reason("/r/notes.md", root: Self.root, ignored: { _, _ in true }) != nil)
            }

            @Test func `an admitted path is written`() {
                #expect(Fleet.Guard.Placement.reason("/r/Sources/A.swift", root: Self.root, ignored: { _, _ in false }) == nil)
            }

            @Test(arguments: ["/r/.build/debug/x", "/r/DerivedData/x", "/tmp/scratchpad/notes.md"])
            func `build output and paths outside every repository are never refused`(path: Swift.String) {
                #expect(Fleet.Guard.Placement.reason(path, root: Self.root, ignored: { _, _ in true }) == nil)
            }

            @Test func `the path git is asked about is relative to the root`() {
                var asked: Swift.String?
                let reason = Fleet.Guard.Placement.reason("/r/a/b.md", root: Self.root) { _, relative in
                    asked = relative
                    return false
                }
                #expect(reason == nil)
                #expect(asked == "a/b.md")
            }

            @Test func `git answers which new files the write tool may make`() throws {
                let scratch = try Fleet.Shell.Scratch()
                try scratch.make("kept/.gitignore", "*.md\n")
                try scratch.make("kept/old.md", "")
                let folder = scratch.root.path.description + "/kept"
                try Git.Client().initialize(at: try Path(validating: folder), worktree: .created)
                let program = Fleet.Guard.Program(home: scratch.home, folder: .init(try File.Path(folder)))
                func write(_ path: Swift.String) -> Swift.String {
                    let payload = #"{"tool_name":"Write","tool_input":{"file_path":"\#(path)","content":""}}"#
                    return program.run(["hook", "PreToolUse"]) { payload.utf8.map(Byte.init(bitPattern:)) }.output
                }
                #expect(write(folder + "/notes/new.md").contains("notes/new.md is a path kept's .gitignore does not admit."))
                #expect(write("new.md").contains("new.md is a path kept's .gitignore does not admit."))
                #expect(write(folder + "/old.md").isEmpty)
                #expect(write(folder + "/new.swift").isEmpty)
            }
        }
    }
#endif
