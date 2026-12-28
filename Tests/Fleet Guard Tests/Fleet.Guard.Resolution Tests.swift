#if Command && !os(Windows)
    import File_System
    import Fleet
    import Fleet_Guard
    import Fleet_Shell
    import Fleet_Shell_Test_Support
    import Testing

    extension Fleet.Guard.Resolution {
        @Suite struct Test {
            @Test(arguments: [
                "swift package update",
                "cd /r && swift package update > /tmp/update.log 2>&1; echo \"update exit $?\"",
                "swift package update 2>&1 | tail -3",
                "(cd Probe && swift package update >/dev/null 2>&1; echo probe $?)",
                "swift package --scratch-path .build-wasm update",
                "swift package update --dry-run",
                "swift package update --scratch-path '/tmp/scratch pad'/s-'as' > '/tmp/scratch pad'/u-'as'.log 2>&1",
                "rm -f Package.resolved && swift package update",
                "git diff Package.resolved",
                "git rm -q --cached Package.resolved",
                "git add Package.resolved Sources && git commit -m \"Pin moved with swift package update alpha\"",
                "grep -A3 '\"alpha\"' Package.resolved | grep revision",
                "gh issue comment 2 -b \"$(cat <<'EOF'\nran swift package update alpha\ngit checkout -- Package.resolved\nEOF\n)\"",
                "swift package edit alpha",
                "swift build --only-use-versions-from-resolved-file",
                "git checkout -- Sources",
                "git checkout -- Package.resolved",
                "git -C alpha checkout -q Package.resolved 2>/dev/null; git add -A",
                "git restore Probe/Package.resolved",
                "cd /r && git restore Package.resolved && git pull --ff-only",
                "git restore --staged Package.resolved",
                "git restore --source=HEAD Package.resolved",
                "git checkout HEAD -- Package.resolved",
                "git stash push -- Package.resolved",
                "git reset --hard origin/main",
                "git checkout main",
                "swift package resolve",
                "swift package resolve --scratch-path .build-wasm",
                "swift package update --traits Command",
                "swift package update --netrc-file /tmp/netrc",
                "swift package update --sanitize address",
                "python3 - <<'EOF'\nprint(open('Package.resolved').read())\nEOF\nswift build",
                "node -e \"console.log(require('fs').readFileSync('Package.resolved', 'utf8'))\"",
                "sed -i '' '/revision:/d' Package.swift",
                "sed -i '' 's/revision: \"abc\"/branch: \"main\"/' Package.swift",
                "sed -n '/exact:/p' Package.swift",
            ])
            func `a command that moves no pin by hand passes`(command: Swift.String) throws {
                let scratch = try Fleet.Shell.Scratch()
                #expect(Fleet.Guard(home: scratch.home).reason(command: command, in: scratch.shop) == nil)
            }

            @Test(arguments: [
                "swift package update alpha",
                "cd /tmp/host-work && swift package update alpha beta gamma 2>&1 | tail -3",
                "export TOOLCHAINS=x && swift package --scratch-path .build-wasm update alpha >/dev/null 2>&1",
                "TOOLCHAINS=x swift package update alpha",
                "xcrun swift package update alpha",
                "swift package update --scratch-path /tmp/scratch alpha",
                "swift package resolve alpha --version 1.2.3",
                "swift package resolve --revision abc123 alpha",
                "git checkout HEAD~1 -- Package.resolved",
                "git checkout origin/main Package.resolved",
                "git restore --source=HEAD~3 Package.resolved",
                "git restore -s origin/main -- Package.resolved",
                "git show HEAD:Package.resolved > Package.resolved",
                "git add -f Package.resolved",
                "sed -i '' 's/abc/def/' Package.resolved",
                "cp ../other/Package.resolved Package.resolved",
                "bash -lc 'swift package update alpha'",
                "if true; then swift package update alpha; fi",
                "for i in 1 2; do swift package update alpha; done",
                "timeout 60 swift package update alpha",
                "nice -n 5 swift package update alpha",
                "env -u X swift package update alpha",
                "xcrun --toolchain swift swift package update alpha",
                "/opt/tools/lane.sh swift package update alpha",
                "bash /opt/tools/lane.sh swift package update alpha",
                "cp ../other/Package.resolved .",
                "mv /tmp/Package.resolved ./",
                "tee Package.resolved Other.txt",
                "perl -0pi -e 's/a/b/' Package.resolved",
                "sed -Ei 's/a/b/' Package.resolved",
                "echo \"$(echo x > Package.resolved)\"",
                "python3 - <<'EOF'\nopen('Package.resolved','w')\nEOF\nswift build",
                "ruby -e \"File.write('Package.resolved', '')\"",
                "node -e \"require('fs').writeFileSync('Package.resolved', '')\"",
                "sed -i '' 's/branch: \"main\"/revision: \"abc\"/' Package.swift",
                "sed -i '' 's/branch: \"main\"/exact: \"1.2.3\"/' Package@swift-6.2.swift",
                "perl -pi -e 's{branch: \"main\"}{revision: \"abc\"}' Package.swift",
            ])
            func `a command that moves a pin by hand is refused`(command: Swift.String) throws {
                let scratch = try Fleet.Shell.Scratch()
                #expect(Fleet.Guard(home: scratch.home).reason(command: command, in: scratch.shop) != nil)
            }

            @Test(arguments: [
                "git -C 'a\tb' checkout HEAD~1 -- Package.resolved",
                "git -C 'a\tb' -C .. add -f Package.resolved",
                "python3 - <<'E'\nopen('a\\tb/Package.resolved', 'w')\nE",
            ])
            func `a pin file under a name no file system takes is refused all the same`(command: Swift.String) throws {
                let scratch = try Fleet.Shell.Scratch()
                #expect(Fleet.Guard(home: scratch.home).reason(command: command, in: scratch.shop) != nil)
            }

            @Test func `a copy into a folder outside every repository passes`() throws {
                let scratch = try Fleet.Shell.Scratch()
                try scratch.make("backup/notes.txt", "")
                let command = "cp Package.resolved ../backup/"
                #expect(Fleet.Guard(home: scratch.home).reason(command: command, in: scratch.shop) == nil)
            }

            @Test func `Package.resolved is never edited by hand`() {
                #expect(Fleet.Guard.Resolution.reason(path: "/r/Package.resolved", old: "a", new: "b") != nil)
                #expect(Fleet.Guard.Resolution.reason(path: "/r/.build/checkouts/x/Package.resolved", old: "a", new: "b") == nil)
            }

            @Test func `a manifest may not gain or change a revision or exact requirement`() {
                let branch = #".package(url: "https://github.com/a/b", branch: "main"),"#
                let revision = #".package(url: "https://github.com/a/b", revision: "abc123"),"#
                let other = #".package(url: "https://github.com/a/b", revision: "def456"),"#
                let exact = #".package(url: "https://github.com/a/b", exact: "1.2.3"),"#
                func reason(_ path: Swift.String, _ old: Swift.String, _ new: Swift.String) -> Swift.String? {
                    Fleet.Guard.Resolution.reason(path: path, old: old, new: new)
                }
                #expect(reason("/r/Package.swift", branch, revision) != nil)
                #expect(reason("/r/Package.swift", branch, exact) != nil)
                #expect(reason("/r/Package.swift", revision, other) != nil)
                #expect(reason("/r/Package@swift-6.2.swift", branch, revision) != nil)
                #expect(reason("/r/Package.swift", revision, branch) == nil)
                #expect(reason("/r/Package.swift", revision, revision + "\n") == nil)
                #expect(reason("/r/Package.swift", "", #"branch: "identity""#) == nil)
                #expect(reason("/r/Package.swift", branch, "// never exact: here\n" + branch) == nil)
                #expect(reason("/r/Sources/A.swift", "", revision) == nil)
            }
        }
    }
#endif
