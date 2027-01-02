#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Command
    import JSON
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Fork.Upstreams {
        @Suite(.instance) struct Test {
            @Test
            func `a line of three or four words is a fork, and any other is left out`() {
                let rows = Fleet.Application.Fork.Upstreams.rows("a/b 1 2\na/c 1 2 u/c\na/d 1\na/e 1 2 u/e more\n\n")
                #expect(rows == [.init(repository: "a/b", matches: "1", latest: "2", upstream: ""), .init(repository: "a/c", matches: "1", latest: "2", upstream: "u/c")])
                #expect(Fleet.Application.Fork.Upstreams.name(of: "a/b") == "b")
                #expect(Fleet.Application.Fork.Upstreams.name(of: "").isEmpty)
            }

            @Test
            func `each option names its file or folder`() throws {
                let options = ["--grew", "g", "--marks", "m", "--work", "w", "--compared", "c"]
                let command = try Command.parse(Fleet.Application.Fork.Upstreams.self, from: options, initial: .init())
                #expect([command.grew, command.marks, command.work, command.compared] == ["g", "m", "w", "c"])
            }

            @Test(.hang)
            func `a fork is compared with its upstream's newest tag and marked, and one that cannot be is a warning`() async throws {
                let stage = try Fleet.Application.Stage()
                let manifest =
                    "// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"m\", "
                    + "products: [.library(name: \"M\", targets: [\"M\"])], targets: [.target(name: \"M\")])\n"
                for (folder, source) in [("acme/m", "public struct A {}\npublic struct Lost {}\n"), ("rule-forks/m", "public struct A {}\n"), ("rule-forks/n", "public struct A {}\n")] {
                    try stage.write(manifest, to: "origin/\(folder)/Package.swift")
                    try stage.write(source, to: "origin/\(folder)/Sources/M/M.swift")
                    _ = try await stage.repository("origin/\(folder)", tags: ["1.0.0", "1.1.0"])
                }
                let rows = ["m", "n"].map { #"{"repository": "rule-forks/\#($0)", "class": "fork", "upstream": "https://github.com/acme/m", "matches": "1.0.0"}"# }
                try stage.write(#"{"placement": [\#(rows.joined(separator: ","))]}"#, to: "placement.json")
                try stage.write(#"{"entries": []}"#, to: "packages.json")
                try stage.tool("curl", "for last; do :; done; cat \"\(stage.root)/${last##*/}\"")
                try stage.write("rule-forks/m 1.0.0 1.1.0\nrule-forks/n 1.1.0 1.1.0\nrule-forks/gone 1.0.0 1.1.0\n", to: "work/grew.txt")

                try stage.write("stale", to: "work/forks/m/file")

                let ended = try await stage.run("fork", "upstreams", environment: stage.redirected)
                #expect(ended.out.contains("::warning::rule codes fork upstreams could not compare rule-forks/gone with 1.1.0: "))
                #expect(ended.out.contains("cannot clone rule-forks/gone: "))
                #expect(try stage.text("work/compared.txt") == "rule-forks/m 1.0.0 1.1.0\n", "\(ended.out)")
                for name in ["m", "n"] {
                    #expect(try stage.text("work/compared/\(name)") == "1.1.0\n")
                    let gaps = try stage.text("work/surface-\(name).jsonl").split(separator: "\n").map { try JSON.parse(Swift.String($0)) }
                    #expect(gaps.map { Swift.String($0["symbol"]) } == ["Lost"])
                }
                #expect(try !stage.exists("work/compared/gone"))
            }

            @Test(.hang)
            func `no fork that grew leaves an empty list, and a folder that cannot be made or a file that cannot be written ends with the status 2`() async throws {
                let stage = try Fleet.Application.Stage()
                #expect(try await stage.run("fork", "upstreams").out.isEmpty)
                #expect(try stage.text("work/compared.txt").isEmpty)
                #expect(try stage.exists("work/compared") && stage.exists("work/forks"))
                try stage.write("", to: "file")
                #expect(try await stage.run("fork", "upstreams", "--marks", "file/marks", exit: 2).err.contains("cannot create file/marks: "))
                #expect(try await stage.run("fork", "upstreams", "--compared", "file/compared", exit: 2).err.contains("cannot write file/compared: "))
            }
        }
    }
#endif
