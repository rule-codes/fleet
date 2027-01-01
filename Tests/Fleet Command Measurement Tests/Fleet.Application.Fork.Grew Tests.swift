#if Command
    import Fleet_Command_Test_Support
    import JSON
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Fork.Grew {
        @Suite struct Test {
            @Test
            func `versions are ordered as sort -V orders them`() {
                #expect(Fleet.Application.Fork.Grew.newer("1.10.0", than: "1.9.2"))
                #expect(Fleet.Application.Fork.Grew.newer("v2.0.0", than: "v1.12.0"))
                #expect(!Fleet.Application.Fork.Grew.newer("1.2.0", than: "1.2.0"))
                #expect(!Fleet.Application.Fork.Grew.newer("1.2.0", than: "1.10.0"))
                #expect(Fleet.Application.Fork.Grew.newer("1.2.0.1", than: "1.2.0"))
            }

            @Test
            func `only a fork that is not archived and states its upstream, version and newest tag is a row`() throws {
                let placement = try JSON.parse(
                    #"{"placement":[{"repository":"f/a","class":"fork","upstream":"u/a","matches":"1.0.0","latest":"1.1.0"},"#
                        + #"{"repository":"f/b","class":"fork","archived":true,"upstream":"u/b","matches":"1.0.0","latest":"1.1.0"},"#
                        + #"{"repository":"f/c","class":"fork","upstream":"u/c","matches":"1.0.0","latest":null},"#
                        + #"{"repository":"f/d","class":"library","upstream":"u/d","matches":"1.0.0","latest":"1.1.0"}]}"#
                )
                #expect(Fleet.Application.Fork.Grew.rows(placement) == [.init(repository: "f/a", matches: "1.0.0", latest: "1.1.0", upstream: "u/a")])
                let text = Fleet.Application.Fork.Grew.text(Fleet.Application.Fork.Grew.rows(placement))
                #expect(Fleet.Application.Fork.Upstreams.rows(text) == Fleet.Application.Fork.Grew.rows(placement))
            }
        }
    }

    #if !os(Windows)
        extension Fleet.Application.Fork.Grew.Test {
            static func stage() throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                let rows = [("a", "1.0.0", "1.1.0"), ("b", "1.1.0", "1.1.0"), ("c", "1.0.0", "1.2.0")].map { name, matches, latest in
                    #"{"repository":"f/\#(name)","class":"fork","upstream":"u/\#(name)","matches":"\#(matches)","latest":"\#(latest)"}"#
                }
                try stage.write(#"{"placement":[\#(rows.joined(separator: ","))]}"#, to: "work/placement.json")
                try stage.write("1.2.0\n", to: "marks/c")
                try stage.write("1.0.5\n", to: "marks/a")
                return stage
            }

            @Test(.hang)
            func `a fork that grew is named, one compared already or that matches is not, and the count goes to the output`() async throws {
                let stage = try Self.stage()
                try stage.write("before=1\n", to: "output")
                let ended = try await stage.run("fork", "grew", "--marks", "marks", "--output", "output")
                #expect(
                    ended.out.split(separator: "\n") == [
                        "f/a matches 1.0.0; its upstream's newest tag is 1.1.0", "f/b matches 1.1.0, its upstream's newest tag",
                        "f/c matches 1.0.0; it was compared with 1.2.0 already",
                    ]
                )
                #expect(try stage.text("work/grew.txt") == "f/a 1.0.0 1.1.0 u/a\n")
                #expect(try stage.text("output") == "before=1\ncount=1\n")
            }

            @Test(.hang)
            func `without marks each fork that grew is named, and the one asked for whatever it matches`() async throws {
                let stage = try Self.stage()
                _ = try await stage.run("fork", "grew", "--into", "out/all.txt", "--output", "new")
                #expect(try stage.text("out/all.txt") == "f/a 1.0.0 1.1.0 u/a\nf/c 1.0.0 1.2.0 u/c\n")
                #expect(try stage.text("new") == "count=2\n")
                let ended = try await stage.run("fork", "grew", "--fork", "F/b", "--marks", "none")
                #expect(ended.out == "f/b matches 1.1.0; its upstream's newest tag is 1.1.0; compared as asked\n")
                #expect(try stage.text("work/grew.txt") == "f/b 1.1.0 1.1.0 u/b\n")
                try stage.write(#"{"placement":[]}"#, to: "other.json")
                #expect(try await stage.run("fork", "grew", "--placement", "other.json").out.isEmpty)
            }

            @Test(.hang)
            func `a placement that cannot be read ends with exit status 2`() async throws {
                let stage = try Fleet.Application.Stage()
                let ended = try await stage.run("fork", "grew", exit: 2)
                #expect(ended.err.hasPrefix("rule codes fork grew: "))
            }

            @Test
            func `a mark is the tag in the file named for the fork, without its white space`() throws {
                let stage = try Self.stage()
                let marked = Fleet.Application.Fork.Grew(marks: "\(stage.root)/marks")
                func mark(_ repository: Swift.String) -> Swift.String? { marked.mark(of: .init(repository: repository, matches: "", latest: "")) }
                #expect(mark("f/c") == "1.2.0")
                #expect(mark("f/b") == nil)
                #expect(Fleet.Application.Fork.Grew().mark(of: .init(repository: "f/c", matches: "", latest: "")) == nil)
            }

            @Test
            func `words are ordered by their letters, and a version without its last part is the older`() {
                #expect(Fleet.Application.Fork.Grew.newer("1.0.0-beta", than: "1.0.0-alpha"))
                #expect(!Fleet.Application.Fork.Grew.newer("1.0.0-alpha", than: "1.0.0-beta"))
                #expect(!Fleet.Application.Fork.Grew.newer("1.0", than: "1.0.1"))
                #expect(Fleet.Application.Fork.Grew.chunks("").isEmpty)
                #expect(Fleet.Application.Fork.Grew.chunks("v12.a") == ["v", "12", ".a"])
                #expect(Fleet.Application.Fork.Grew.rows(JSON.object([])).isEmpty)
            }
        }
    #endif

    extension Fleet.Application.Fork.Issues {
        @Suite struct Test {
            @Test
            func `a missing or spi gap that the README does not list is new`() throws {
                let gaps = try [
                    #"{"kind":"missing","listed":false,"module":"M","symbol":"a","group":"","upstreamDeclaration":"func a()"}"#,
                    #"{"kind":"spi","listed":false,"module":"M","symbol":"b","group":"G","upstreamDeclaration":"func b()"}"#,
                    #"{"kind":"missing","listed":true,"module":"M","symbol":"c","group":"","upstreamDeclaration":"func c()"}"#,
                    #"{"kind":"added","listed":false,"module":"M","symbol":"d","group":"","upstreamDeclaration":""}"#,
                ].map { line in try JSON.parse(line) }
                let new = Fleet.Application.Fork.Issues.new(gaps)
                #expect(new.count == 2)
                let row = Fleet.Application.Fork.Grew.Row(repository: "f/a", matches: "1.0.0", latest: "1.1.0", upstream: "https://github.com/u/a")
                let release = Fleet.Application.Fork.Issues.Release(tag: "1.1.0", native: [], advisories: [])
                let body = Fleet.Application.Fork.Issues.body(row, release, gaps: new, run: "R")
                #expect(body.contains("- missing `M.a`: func a()\n- spi `M.b` (SPI G): func b()\n"))
                #expect(body.hasSuffix("Found by the census workflow, run R.\n"))
            }

            @Test
            func `each version tag after the matched one gets an issue, also one that only repairs`() {
                let listed = ["1.0.0", "1.0.1", "1.1.0", "v1.0.2", "1.1.0-beta.1", "1.2.0", "nightly"].map { "abc\trefs/tags/\($0)\n" }.joined()
                #expect(Fleet.Application.Fork.Issues.Release.tags(listed, after: "1.0.0", to: "1.1.0") == ["1.0.1", "v1.0.2", "1.1.0"])
                #expect(Fleet.Application.Fork.Issues.Release.tags("", after: "1.0.0", to: "1.1.0") == ["1.1.0"])
                let row = Fleet.Application.Fork.Grew.Row(repository: "f/a", matches: "1.0.0", latest: "1.1.0", upstream: "https://github.com/u/a")
                let plain = Fleet.Application.Fork.Issues.Release(tag: "1.0.1", native: [], advisories: [])
                #expect(Fleet.Application.Fork.Issues.title(row, plain) == "Upstream 1.0.1 is newer than 1.0.0, which the fork matches")
                let body = Fleet.Application.Fork.Issues.body(row, plain, gaps: [], run: "R")
                #expect(body.contains("C sources: unchanged since `1.0.0`."))
                #expect(body.contains("no published advisory"))
                #expect(!body.contains("Public API"))
            }

            @Test
            func `an issue names the advisory its tag repairs, the C sources that changed, and what could not be read`() throws {
                let json = try JSON.parse(
                    #"{"ghsa_id":"GHSA-1","severity":"high","summary":"A bound is not checked","html_url":"https://example.com/1","vulnerabilities":[{"patched_versions":">= 1.0.1, 0.9.8"}]}"#
                )
                let advisory = try #require(Fleet.Application.Fork.Issues.Advisory(json))
                #expect(advisory.isRepaired(by: "v1.0.1") && advisory.isRepaired(by: "0.9.8") && !advisory.isRepaired(by: "1.0.10"))
                let native = Fleet.Application.Fork.Issues.Release.native(in: "Sources/C/a.c\nSources/C/include/a.h\nSources/A.swift\nx.c/README\n")
                #expect(native == ["Sources/C/a.c", "Sources/C/include/a.h"])
                let row = Fleet.Application.Fork.Grew.Row(repository: "f/a", matches: "1.0.0", latest: "1.0.1", upstream: "https://github.com/u/a")
                let release = Fleet.Application.Fork.Issues.Release(tag: "1.0.1", native: native, advisories: [advisory])
                #expect(Fleet.Application.Fork.Issues.title(row, release) == "Upstream 1.0.1 repairs a security fault, and the fork matches 1.0.0")
                let body = Fleet.Application.Fork.Issues.body(row, release, gaps: nil, run: "R")
                #expect(body.contains("- [GHSA-1](https://example.com/1), severity high: A bound is not checked\n"))
                #expect(body.contains("C sources: 2 files"))
                #expect(body.contains("Public API: not compared"))
                let unread = Fleet.Application.Fork.Issues.body(row, .init(tag: "1.0.1"), gaps: nil, run: "R")
                #expect(unread.contains("advisories could not be read") && unread.contains("C sources: could not be compared."))
            }

            @Test
            func `a refused issue says what GitHub answered`() {
                let refused = Fleet.Application.Fork.Issues.refusal(#"{"message":"Issues has been disabled in this repository.","status":"410"}"#)
                #expect(refused == "; GitHub answered: Issues has been disabled in this repository.")
                #expect(Fleet.Application.Fork.Issues.refusal("").isEmpty)
            }

            @Test
            func `an issue whose title names the tag is the issue of that tag`() throws {
                let issues = try JSON.parse(#"[{"title":"Upstream 1.1.0 declares 2 public or SPI declarations the fork lacks"}]"#)
                #expect(Fleet.Application.Fork.Issues.known(issues, latest: "1.1.0"))
                #expect(!Fleet.Application.Fork.Issues.known(issues, latest: "1.1"))
            }
        }
    }
#endif
