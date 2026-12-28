#if Command
    import Git
    import Fleet
    import Testing

    import struct Swift.String

    @testable import Fleet_CI_Validation

    extension Fleet.CI.Validation.Index {
        @Suite
        struct Test {
            static func repository() throws -> Scratch {
                let repository = Scratch()
                #expect(try repository.git(["init", "-q"]) == 0)
                return repository
            }

            @Test func `a folder that is no repository gives Git's own message`() throws {
                let folder = Scratch()
                do throws(Fleet.CI.Validation.Defect) {
                    _ = try Fleet.CI.Validation.Index.paths(in: folder.root)
                    Issue.record("the folder was read as a repository")
                } catch {
                    #expect(error.message.contains("fatal: not a git repository"))
                }
            }

            @Test func `a force added ignored path is a tracked path`() throws {
                let repository = try Self.repository()
                repository.write("/*\n", to: ".gitignore")
                repository.write("evidence", to: "tracked.txt")
                #expect(try repository.git(["add", "--force", "tracked.txt"]) == 0)
                #expect(try Fleet.CI.Validation.Index.paths(in: repository.root) == ["tracked.txt"])
            }

            @Test func `an ambient alternate empty index cannot hide the real index`() throws {
                let repository = try Self.repository()
                repository.write("/*\n", to: ".gitignore")
                repository.write("evidence", to: "tracked.txt")
                #expect(try repository.git(["add", "--force", "tracked.txt"]) == 0)
                #expect(
                    try repository.git(
                        ["read-tree", "--empty"],
                        environment: ["GIT_INDEX_FILE": repository.path("alternate-index")]
                    ) == 0
                )

                #expect(
                    try Fleet.CI.Validation.Index.paths(
                        in: repository.root,
                        environment: ["GIT_INDEX_FILE": repository.path("alternate-index")]
                    ) == ["tracked.txt"]
                )
            }

            @Test func `an empty repository tracks nothing`() throws {
                let repository = try Self.repository()
                #expect(try Fleet.CI.Validation.Index.paths(in: repository.root).isEmpty)
            }

            @Test func `a git that does not start is an error with its reason`() {
                let defect = #expect(throws: Fleet.CI.Validation.Defect.self) {
                    try Fleet.CI.Validation.Index.paths(in: "/", executable: "/no/such/git")
                }
                #expect(defect?.message.contains("(git did not start: ") == true)
            }

            #if !os(Windows)
                static func said(by script: String) throws -> Result<[Git.Path], Fleet.CI.Validation.Defect> {
                    let folder = Scratch()
                    try folder.script("#!/bin/sh\n\(script)\n", at: "git")
                    do throws(Fleet.CI.Validation.Defect) {
                        return .success(try Fleet.CI.Validation.Index.paths(in: "/root", executable: folder.path("git")))
                    } catch {
                        return .failure(error)
                    }
                }

                @Test func `a list of two records is two paths, spaces and all`() throws {
                    let script = #"printf '100644 a1 0\ta b.txt\000100755 b2 0\tc/d\000'"#
                    #expect(try Self.said(by: script) == .success(["a b.txt", "c/d"]))
                }

                @Test(arguments: [
                    #"100644 a1 1\ta"#, #"100644 a1\ta"#, #"100644 a1 0 0\ta"#, #"100644 a1 0\t../a"#, "100644 a1 0",
                ])
                func `a record that is no merged, tracked path is an error`(_ record: String) throws {
                    guard case .failure(let defect) = try Self.said(by: "printf '\(record)\\000'") else {
                        Issue.record("the record was read")
                        return
                    }
                    #expect(defect.message.contains("git ls-files gave a record that cannot be read: 100644 a1"))
                }

                @Test func `a list that stops in a record is an error`() throws {
                    #expect(
                        try Self.said(by: #"printf '100644 a1 0\ta\000100644'"#)
                            == .failure(.unreadableSubject(root: "/root", reason: "git ls-files gave a list that does not end"))
                    )
                }

                @Test func `a git that fails gives its status and its words`() throws {
                    #expect(
                        try Self.said(by: "printf broken >&2; exit 3")
                            == .failure(.unreadableSubject(root: "/root", reason: "git ls-files ended with 3: broken"))
                    )
                }

                @Test func `a git that is killed is an error`() throws {
                    guard case .failure(let defect) = try Self.said(by: "kill -9 $$") else {
                        Issue.record("the list was read")
                        return
                    }
                    #expect(defect.message.contains("(git was ended: "))
                }

                @Test func `git runs with the folder, no other configuration and only its own place to search`() throws {
                    let script = #"printf '1 2 0\t%s\000' "$1 $2 $3 $GIT_CONFIG_NOSYSTEM $GIT_CONFIG_GLOBAL $HOME $LC_ALL $XDG_CONFIG_HOME ${PATH##*rule-ci-tests} ${GIT_INDEX_FILE-none}""#
                    guard case .success(let paths) = try Self.said(by: script), let said = paths.first?.description else {
                        Issue.record("nothing was read")
                        return
                    }
                    #expect(said.hasPrefix("-C /root ls-files 1 /dev/null /dev/null C /dev/null /"))
                    #expect(said.hasSuffix(" none"))
                }
            #endif
        }
    }
#endif
