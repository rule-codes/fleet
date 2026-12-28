#if Command && !os(Windows)
    import File_System
    import Fleet
    import Fleet_Shell
    import Fleet_Shell_Test_Support
    import Testing

    @Suite struct `Fleet.Shell.Run Tests` {
        static func written(_ command: Swift.String, in folder: File.Directory = .init("/")) -> [Swift.String] {
            let shell = Fleet.Shell(home: "/home/me", following: .files)
            return shell.runs(command, in: folder).flatMap(shell.writes).map { "\($0.path) \($0.manner)" }
        }

        static func python(_ lines: Swift.String...) -> Swift.String { "python3 - A.swift <<'E'\n\(lines.joined(separator: "\n"))\nE" }

        static func ruby(_ lines: Swift.String...) -> Swift.String { "ruby - <<'E'\n\(lines.joined(separator: "\n"))\nE" }

        static func node(_ lines: Swift.String...) -> Swift.String { "node - <<'E'\n\(lines.joined(separator: "\n"))\nE" }

        @Test(
            arguments: [
                ("p = 'Sources/'\np += 'A.swift'\nopen(p, 'w')", ["/Sources/A.swift"]),
                ("p: str = 'B.swift'\nopen(p, 'w')", ["/B.swift"]),
                ("p = 'B.swift'\np == 'C.swift'\nopen(p, 'w')", ["/B.swift"]),
                ("print(\n1)\np = 'B.swift'\nopen(p, 'w')", ["/B.swift"]),
                ("p = \\\n'B.swift'\nopen(p, 'w')", ["/B.swift"]),
                ("import sys\nopen(sys.argv[1], 'w')", ["/A.swift"]),
                ("import sys\nf = sys.argv[1:]\nopen('x/' + f[0], 'w')", ["/x/A.swift"]),
                ("for f in ('B.swift', 'C.swift'): open(f, 'w')", ["/B.swift", "/C.swift"]),
                ("for f in sorted(['C.swift', 'B.swift']): open(f, 'w')", ["/C.swift", "/B.swift"]),
                ("open('Sources/' + ['B.swift', 'C.swift'][1].strip(), 'w')", ["/Sources/C.swift"]),
                ("open('Sources/' 'B.swift', 'w')", ["/Sources/B.swift"]),
                ("open((('B.swift')), 'w')", ["/B.swift"]),
                ("(Path('Sources/Old.swift').parent / 'B.swift').write_text('')", ["/Sources/B.swift"]),
                ("Path('Sources').joinpath('Shop', 'B.swift').resolve().write_text('')", ["/Sources/Shop/B.swift"]),
                ("(Path.home() / 'B.swift').write_text('')", ["/home/me/B.swift"]),
                ("(Path.cwd() / 'B.swift').write_text('')", ["/B.swift"]),
                ("(Path() / 'B.swift').write_text('')", ["/B.swift"]),
                ("Path('~/B.swift').expanduser().write_text('')", ["/home/me/B.swift"]),
                ("open(os.path.expanduser('~/B.swift'), 'w')", ["/home/me/B.swift"]),
                ("open(os.path.expanduser('B.swift'), 'w')", ["/B.swift"]),
                ("open(os.path.join(os.path.dirname('Sources/Old.swift'), 'B.swift'), 'w')", ["/Sources/B.swift"]),
                ("['B.swift', 'C.swift'][1].write_text('')", ["/C.swift"]),
                ("fs.promises.open('B.swift', 'w')", ["/B.swift"]),
                ("Path('B.swift').open('w')", ["/B.swift"]),
                ("fileinput.input('B.swift', inplace=True)", ["/B.swift"]),
                ("fileinput.input(files='B.swift', inplace=True)", ["/B.swift"]),
                ("Path('x').rename('B.swift')", ["/B.swift"]),
                ("Path('x').replace('B.swift')", ["/B.swift"]),
                ("shutil.copy('x/B.swift', 'Sources/')", ["/Sources/B.swift"]),
                ("open(f'{{B}}.swift', 'w')", ["/{B}.swift"]),
                ("open(r'a\\b.swift', 'w')", ["/a\\b.swift"]),
                ("open('B\\\n.swift', 'w')", ["/B.swift"]),
                ("x = 'open\nopen('B.swift', 'w')", ["/B.swift"]),
                ("x = f'{open\nopen('B.swift', 'w')", ["/B.swift"]),
                ("p = 'B.swift'\nwork(1,\np = 'C.swift')\nopen(p, 'w')", ["/B.swift"]),
                ("copyfile(x, 'B.swift')", ["/B.swift"]),
                ("open('B.swift', 'w')\np = [", ["/B.swift"]),
                ("open(os.path.join('Sources', '/B.swift'), 'w')", ["/B.swift"]),
            ] as [(Swift.String, [Swift.String])]
        )
        func `a Python script's path is worked out as Python does`(script: Swift.String, paths: [Swift.String]) {
            #expect(Self.written(Self.python(script)) == paths.map { "\($0) changed" })
        }

        @Test func `an escaped character is the one it stands for`() {
            #expect(Self.written(Self.python("open('a\\tb\\nc\\'d.swift', 'w')"), in: .init("/work")) == ["/work/a\tb\nc'd.swift changed"])
        }

        @Test(arguments: [
            "p = 'B.swift'\ndef edit(p):\n    open(p, 'w')", "open('B.swift'[0], 'w')", "open(['B.swift'][99999999999999999999], 'w')",
            "open(Path('B.swift').name, 'w')", "open(work('B.swift'), 'w')", "open(os.path.join(x, 'B.swift'), 'w')",
            "open('B.swift' + x, 'w')", "open(('B.swift', x), 'w')", "shutil.copy('B.swift', x)", "x.rename(y + 'B.swift')",
            "for x y: open(x, 'w')\n'B.swift'", ".write_text('B.swift')", "+.write_text('B.swift')", "fileinput.input(inplace=True)\n'B.swift'",
            "open(p., 'w')\n'B.swift'", "for f in ['B.swift', x]: open(f, 'w')", "open('B.swift'('x'), 'w')", "open('B.swift'.encode(), 'w')", "open(os.path.join('x', y), 'w')\n'B.swift'",
            "open('B.swift' if x else y, 'w')", "open(3, 'w')\n'B.swift'", "open(f'{x}.swift', 'w')\n'B.swift'", "x\n.write_text('B.swift')",
            "open('\(Swift.String(repeating: "a", count: 4_096))' + 'B.swift', 'w')", "open(['B.swift'] + 'x', 'w')",
        ])
        func `where a script does not state the path it writes, the Swift file it names is a guess`(script: Swift.String) {
            #expect(Self.written("python3 - <<'E'\n\(script)\nE") == ["/B.swift guessed"])
        }

        @Test(arguments: [
            "fileinput.input('B.swift')", "shutil.copy('B.swift')", "d.copyfile('x', 'B.swift')", "s.replace(x)", "io.open 'B.swift', 'w'",
            "fs[0].open('B.swift', 'w')", "open('B.swift', 'rb')", "shutil.copy(x, 'Sources/')", "open('B.swift')", "sys.stdout.write('B.swift')",
        ])
        func `a call that writes no file it names is no write`(script: Swift.String) {
            #expect(Self.written(Self.python(script)) == [])
        }

        @Test(
            arguments: [
                (ruby("n = 'B'", "File.write(\"#{n}.swift\", '')"), ["/B.swift"]),
                (ruby("File.write('#{n}.swift', '')"), ["/#{n}.swift"]),
                (ruby("File.write 'B.swift', 'x'"), ["/B.swift"]),
                (ruby("def edit", "File.write 'B.swift' do", "end"), ["/B.swift"]),
                (ruby("File.write = 1"), []),
                (ruby("File.open(File.expand_path('~/B.swift'), 'w')"), ["/home/me/B.swift"]),
                (node("/* writeFileSync('B.swift') * */ writeFileSync('C.swift', 1 / 2) // writeFileSync('D.swift')"), ["/C.swift"]),
                (node("for (const f of ['B.swift', 'C.swift']) fs.writeFileSync(f, '')"), ["/B.swift", "/C.swift"]),
                (node("writeFileSync('Sources/' + await new Path('B.swift'), '')"), ["/Sources/B.swift"]),
                (node("fs.writeFileSync(`${\n'B'\n}.swift`, '')"), ["/B.swift"]),
                (node("x(`${ {a: 1} }`)", "fs.writeFileSync('B.swift', '')"), ["/B.swift"]),
                (node("fs.writeFileSync(`#{B}.swift`, '')"), ["/#{B}.swift"]),
                (node("copyFileSync(x, 'B.swift')"), ["/B.swift"]),
                ("node - B.swift <<'E'\nconst a = process.argv\nfs.writeFileSync('x/' + a.slice(2)[0], '')\nE", ["/x/B.swift"]),
                (ruby("File.write(Pathname.new('B.swift').to_s, '')"), ["/B.swift"]),
                ("ruby -r fileutils -e \"File.write('B.swift', '')\"", ["/B.swift"]),
                ("ruby -m - <<'E'\nFile.write('B.swift', '')\nE", ["/B.swift"]),
                ("node --print \"fs.writeFileSync('B.swift', '')\"", ["/B.swift"]),
                ("python3 -c \"open('B.swift', 'w'); x\"", ["/B.swift"]), ("python3 -c \"open('B.swift', 'w'); 'x\"", ["/B.swift"]),
                ("node -e \"fs.writeFileSync(process.argv[1], '')\" B.swift", ["/B.swift"]),
                ("node --eval \"fs.writeFileSync('B.swift', '')\"", ["/B.swift"]),
                ("node -r fs -p \"fs.writeFileSync('B.swift', '')\"", ["/B.swift"]),
                ("node - B.swift <<'E'\nfs.writeFileSync(process.argv[2], '')\nE", ["/B.swift"]),
                ("python3 -W ignore -u -c \"open('B.swift', 'w')\"", ["/B.swift"]),
                ("python3 <<'E'\nopen('B.swift', 'w')\nE", ["/B.swift"]),
                ("python3 -c", []), ("python3 --version", []), ("python3 -m edit <<'E'\nopen('B.swift', 'w')\nE", []), ("python3 none.py", []),
            ] as [(Swift.String, [Swift.String])]
        )
        func `Ruby, Node and the options of an interpreter are read as their own`(command: Swift.String, paths: [Swift.String]) {
            #expect(Self.written(command) == paths.map { "\($0) changed" })
        }

        @Test(
            arguments: [
                ("cp B.swift Sources/", ["/Sources/B.swift placed"]), ("cp B.swift A.swift", ["/A.swift changed"]), ("cp x/A.swift A.swift", ["/A.swift changed"]),
                ("rm A.swift", ["/A.swift removed"]),
                ("bash <<< 'echo x > A.swift'", ["/A.swift changed"]), ("bash tee A.swift", ["/A.swift changed"]),
                ("bash <<'A'\nbash <<'B'\necho x > A.swift\nB\nA", ["/A.swift changed"]),
                ("bash <<'A'\nbash <<'B'\nbash <<'C'\necho x > A.swift\nC\nB\nA", []), ("bash", []), ("swift", []),
                ("patch -d Sources -p 1 <<'E'\n--- a/A.swift\n+++ b/A.swift\nE", ["/Sources/A.swift patched"]),
                ("patch --directory Sources <<'E'\n--- a/A.swift\n+++ b/A.swift\nE", ["/Sources/A.swift patched"]),
                ("patch <<'E'\n--- A.swift\n+++ A.swift\nE", ["/A.swift patched"]), ("patch", []), ("patch -d", []),
                ("patch none.patch <<'E'\n--- A.swift\n+++ A.swift\nE", ["/A.swift patched"]), ("git add -f A.swift", ["/A.swift forced"]), ("git stash", []),
                ("git -C Sources rm A.swift", ["/Sources/A.swift removed"]), ("git -C Sources -C B/.. rm A.swift", ["/Sources/A.swift removed"]),
                ("git -C Sources -C /other rm A.swift", ["/other/A.swift removed"]), ("git apply --check", []),
            ] as [(Swift.String, [Swift.String])]
        )
        func `a command writes each file in its own manner`(command: Swift.String, writes: [Swift.String]) {
            #expect(Self.written(command) == writes)
        }

        @Test func `a file restored from a commit, and one checked out by force, say so`() throws {
            let restored = Self.written("git checkout HEAD~1 -- A.swift")
            #expect(restored.count == 1)
            #expect(try #require(restored.first).hasPrefix("/A.swift restored"))
        }

        @Test func `a script or patch in a file is read from it, unless it is too long`() throws {
            let scratch = try Fleet.Shell.Scratch()
            try scratch.make("shop/edit.sh", "echo x > Sources/A.swift\n")
            try scratch.make("shop/edit.py", "open('Sources/A.swift', 'w')\n")
            try scratch.make("shop/edit", "open('Sources/A.swift', 'w')\n")
            try scratch.make("shop/edit.js", "fs.writeFileSync(process.argv[2], '')\n")
            try scratch.make("shop/a.patch", "--- a/Sources/A.swift\n+++ b/Sources/A.swift\n")
            let line = "echo x > Sources/A.swift\n"
            try scratch.make("shop/long.sh", line + Swift.String(repeating: "#", count: 399_999 - line.utf8.count))
            try scratch.make("shop/longer.sh", line + Swift.String(repeating: "#", count: 400_000 - line.utf8.count))
            for command in [
                "bash --norc edit.sh", "bash -o pipefail edit.sh", "bash < edit.sh", "python3 edit", "node edit.js Sources/A.swift", "python3 edit.py", "bash long.sh", "patch -p1 -i a.patch",
                "patch -p1 a.patch", "git apply a.patch",
            ] { #expect(scratch.writes(command) == ["Sources/A.swift"], "\(command)") }
            #expect(scratch.writes("bash longer.sh").isEmpty)
            #expect(scratch.writes("python3 -m edit").isEmpty)
        }

        @Test func `a guessed file is the one that exists, else one in a folder that does`() throws {
            let scratch = try Fleet.Shell.Scratch()
            #expect(scratch.writes("python3 - <<'E'\nd = 'Sources/Shop SQL'\nopen(x, 'w')\n'Order.swift'\nE") == ["Sources/Shop SQL/Order.swift"])
            #expect(scratch.writes("python3 - <<'E'\nd = 'Sources/None'\nopen(x, 'w')\n'New.swift'\nE") == ["New.swift"])
        }
    }
#endif
