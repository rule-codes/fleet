#if Command && !os(Windows)
    import File_System
    import Fleet
    import Fleet_Shell
    import Fleet_Shell_Test_Support
    import Testing

    extension Fleet.Shell {
        @Suite struct Test {
            static let order = "Sources/Shop SQL/Order.swift"

            @Test(arguments: [
                "cat > 'Sources/Shop SQL/Order.swift' <<'EOF'\nlet a = \"> b.swift\"\nEOF",
                "cat <<EOF >> \"Sources/Shop SQL/Order.swift\"\nx\nEOF\necho done",
                "sed -i '' 's/a/b/' 'Sources/Shop SQL/Order.swift' && swift build 2>&1 | tail -3",
                "perl -pi -e 's/a/b/' Sources/Shop\\ SQL/Order.swift",
                "cd Sources; F=\"Shop SQL/Order.swift\"; echo x > \"$F\"",
                "for f in Sources/*/*.swift; do sed -i '' s/a/b/ \"$f\"; done",
                "git apply <<'E'\n--- a/Sources/Shop SQL/Order.swift\n+++ b/Sources/Shop SQL/Order.swift\nE",
                "patch -p1 <<'E'\n--- a/Sources/Shop SQL/Order.swift\n+++ b/Sources/Shop SQL/Order.swift\nE",
                "git mv 'Sources/Shop SQL/Old.swift' 'Sources/Shop SQL/Order.swift'",
                "dd if=/tmp/x of='Sources/Shop SQL/Order.swift'",
                "swift format -i 'Sources/Shop SQL/Order.swift'",
                "ed 'Sources/Shop SQL/Order.swift'",
                "tee 'Sources/Shop SQL/Order.swift' Other.txt",
                "install /tmp/x 'Sources/Shop SQL/Order.swift'",
                "echo \"$(echo x > 'Sources/Shop SQL/Order.swift')\"",
                "if true; then echo x > 'Sources/Shop SQL/Order.swift'; fi",
                "for i in 1 2; do echo x > 'Sources/Shop SQL/Order.swift'; done",
                "timeout 60 tee 'Sources/Shop SQL/Order.swift'",
                "nice -n 5 tee 'Sources/Shop SQL/Order.swift'",
                "env -u X tee 'Sources/Shop SQL/Order.swift'",
                "xcrun --toolchain swift tee 'Sources/Shop SQL/Order.swift'",
                "command tee 'Sources/Shop SQL/Order.swift'",
                "exec tee 'Sources/Shop SQL/Order.swift'",
                "time tee 'Sources/Shop SQL/Order.swift'",
                "bash <<'E'\necho x > 'Sources/Shop SQL/Order.swift'\nE",
            ])
            func `the shell's own ways to write one file`(command: Swift.String) throws {
                #expect(try Scratch().writes(command) == [Self.order])
            }

            @Test func `a path has a name, a folder and a place under home, and one no file system takes is no file`() throws {
                let shell = Fleet.Shell(home: "/home/me", following: .stated)
                #expect(shell.absolute("~", in: .init("/a")) == "/home/me")
                #expect(shell.absolute("~/b", in: .init("/a")) == "/home/me/b")
                #expect(shell.absolute("../b", in: .init("/a/c")) == "/a/b")
                #expect(["a/b.swift", "b.swift", "/"].map(Fleet.Shell.name) == ["b.swift", "b.swift", "/"])
                #expect(["a/b.swift", "b.swift", "/b"].map(Fleet.Shell.folder) == ["a", ".", "/"])
                #expect(Fleet.Shell.Disk.bytes("/none/at/all") == nil)
                #expect(Fleet.Shell.Disk.bytes(File.Path(checking: "a\0b")) == nil)
                #expect(Fleet.Shell.Disk.bytes("/") == nil)
                #expect(!Fleet.Shell.Disk.holds(File.Path(checking: "a\0b")))
                #expect(!Fleet.Shell.Disk.isFolder(File.Path(checking: "a\0b")))
            }

            @Test func `the folder above that holds a name is found, and none above the top`() throws {
                let scratch = try Scratch()
                let file = scratch.package + "/Sources/Shop SQL/Order.swift"
                #expect(Fleet.Shell.ancestor(of: .init(file), holding: "Package.swift") == .init(scratch.package))
                #expect(Fleet.Shell.ancestor(of: .init(file), holding: "no such name") == nil)
                #expect(Fleet.Shell.ancestor(of: "Sources/A.swift", holding: "Package.swift") == nil)
            }

            @Test func `a folder as the destination, and a nested shell`() throws {
                let scratch = try Scratch()
                #expect(scratch.writes("cp /tmp/New.swift 'Sources/Shop SQL/'") == ["Sources/Shop SQL/New.swift"])
                #expect(scratch.writes("cp /tmp/New.swift 'Sources/Shop SQL'") == ["Sources/Shop SQL/New.swift"])
                #expect(scratch.writes("bash -lc \"echo x > Sources/A.swift\"") == ["Sources/A.swift"])
            }

            @Test func `a shell script is followed only where files are`() throws {
                let scratch = try Scratch()
                try scratch.make("shop/edit.sh", "echo x > Sources/A.swift\n")
                #expect(scratch.writes("bash edit.sh") == ["Sources/A.swift"])
                #expect(scratch.writes("bash edit.sh", following: .stated).isEmpty)
            }

            @Test func `a patch in a file writes what it names`() throws {
                let scratch = try Scratch()
                try scratch.make("shop/a.patch", "--- a/Sources/Shop SQL/Order.swift\n+++ b/Sources/Shop SQL/Order.swift\n")
                #expect(scratch.writes("git apply a.patch") == [Self.order])
            }

            @Test(arguments: [
                "cat 'Sources/Shop SQL/Order.swift' 2>/dev/null", "grep -rn '> x.swift' Sources", "git diff > /dev/null 2>&1",
                "swift test 2>&1 | grep -i error", "sed -n 1,20p Package.swift",
                "perl -MList::Util=first -ne 'print if /x/' 'Sources/Shop SQL/Order.swift'",
                "swift format lint 'Sources/Shop SQL/Order.swift'",
            ])
            func `reading is no write`(command: Swift.String) throws {
                #expect(try Scratch().writes(command).isEmpty)
            }
        }
    }
#endif
