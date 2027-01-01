#if Command && !os(Windows)
    import File_System
    import Fleet
    @testable import Fleet_Shell
    import Fleet_Shell_Test_Support
    import Standard_Library_Extensions_Test_Support
    import Testing

    extension Fleet.Shell.Script {
        @Suite struct Test {
            static let order = "Sources/Shop SQL/Order.swift"

            @Test(arguments: [
                "python3 - <<'E'\np='Sources/Shop SQL/Order.swift'\ns=open(p).read()\nopen(p,'w').write(s)\nE",
                "f='Sources/Shop SQL/Order.swift'; python3 - \"$f\" <<'E'\nimport sys\nopen(sys.argv[1],'w').write('')\nE",
                "python3 - <<'E'\nP='Sources/Shop SQL/'\np=P+'Order.swift'\nopen(p,'w').write('')\nE",
                "python3 -c \"from pathlib import Path; p = Path('Sources') / 'Shop SQL' / 'Order.swift'; p.write_text('')\"",
                "python3 - <<'E'\nimport pathlib\npathlib.Path('Sources/Shop SQL/Order.swift').write_text(\"\"\"a\nb\"\"\")\nE",
                "python3 - <<'E'\nn = 'Order'\nwith open(f'Sources/Shop SQL/{n}.swift', mode='a') as f:\n    f.write('x')\nE",
                "python3 - 'Sources/Shop SQL/Order.swift' <<'E'\nimport sys\nfor p in sys.argv[1:]:\n    open(p, 'r+')\nE",
                "python3 - <<'E'\nimport os\nos.replace('/tmp/a', os.path.join('Sources', 'Shop SQL', 'Order.swift'))\nE",
                "python3 - <<'E'\nimport shutil\nshutil.copy('/tmp/Order.swift', 'Sources/Shop SQL')\nE",
                "ruby -e \"File.write('Sources/Shop SQL/Order.swift', 'x')\"",
                "ruby - <<'E'\nFile.open(File.join('Sources', 'Shop SQL', 'Order.swift'), 'w') { |f| f.puts 'x' }\nE",
                "node -e \"require('fs').writeFileSync('Sources/Shop SQL/Order.swift', 'x')\"",
                "node - <<'E'\nconst fs = require('fs') // write\nconst n = 'Order'\nfs.appendFileSync(`Sources/Shop SQL/${n}.swift`, 'x')\nE",
            ])
            func `a script writes the path it opens for writing`(command: Swift.String) throws {
                #expect(try Fleet.Shell.Scratch().writes(command) == [Self.order])
            }

            @Test func `a path the script does not state is guessed from its texts`() throws {
                let command =
                    "python3 - <<'E'\ndef edit(p, a, b):\n    s = open(p).read()\n    open(p, 'w').write(s.replace(a, b))\n"
                    + "edit('Sources/Shop SQL/Order.swift', 'a', 'b')\nE"
                let scratch = try Fleet.Shell.Scratch()
                #expect(scratch.writes(command) == [Self.order])
                let shell = Fleet.Shell(home: scratch.home, following: .stated)
                #expect(shell.runs(command, in: scratch.shop).flatMap(shell.writes).map(\.manner) == [.guessed])
            }

            @Test(arguments: [
                "python3 - <<'E'\np='Sources/Shop SQL/Order.swift'\ns=open(p).read()\nprint(s)\nE",
                "python3 - <<'E'\nimport json\ns=open('Sources/Shop SQL/Order.swift').read()\njson.dump([s], open('out.json', 'w'))\nE",
                "python3 - <<'E'\n# open('Sources/Shop SQL/Order.swift', 'w')\nprint(\"open('Sources/Shop SQL/Order.swift', 'w')\")\nE",
                "node -e \"console.log(require('fs').readFileSync('Sources/Shop SQL/Order.swift', 'utf8'))\"",
                "ruby -e \"puts File.read('Sources/Shop SQL/Order.swift')\"",
            ])
            func `a script that only reads a Swift file writes none`(command: Swift.String) throws {
                #expect(try Fleet.Shell.Scratch().writes(command).isEmpty)
            }

            @Test(.hang, .bug("https://github.com/rule-codes/Issues/issues/442")) func `a long script takes no longer than its length`() throws {
                let line = "s=s.replace(\"  a.b # c: \\n  x  y\\n\", \"  'a.b.swift # \") ; " + Swift.String(repeating: " ", count: 300)
                let command = "python3 - <<'E'\n" + Swift.String(repeating: line, count: 200) + "\nopen(p,'w').write(s)\nE"
                let scratch = try Fleet.Shell.Scratch()
                let elapsed = ContinuousClock().measure { _ = scratch.writes(command) }
                #expect(elapsed < .seconds(1))
            }
        }
    }
#endif
