#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Git
    import NIST_FIPS_180
    import Fleet
    import Fleet_Sweep
    import Standard_Library_Extensions_Test_Support
    import Sweep
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.List {
        @Suite(.hang) struct Test {
            static func rows(_ sha: Swift.Character) -> Swift.String {
                let other = Swift.String(repeating: "b", count: 40)
                return
                    #"[{"name":"core","sha":"\#(Swift.String(repeating: sha, count: 40))","role":"row"},{"name":"leaf","sha":"\#(other)","role":"outside"},{"name":"apple/log","sha":"\#(other)","role":"package","version":"1.0.0"}]"#
            }

            @Test
            func `a list is written under its digest, which is the last line, and is named only when asked`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write(Self.rows("a"), to: "snapshot.json")
                let list = try Sweep::Sweep.List(parsing: Self.rows("a"))
                let shown = try await stage.run("sweep", "list", "snapshot.json")
                #expect(shown.out == "2 repositories, 1 of them rows, and 1 packages from outside, in work/sweeps/lists/\(list.digest.hex).json\n\(list.digest.hex)\n")
                #expect(try stage.text("work/sweeps/lists/\(list.digest.hex).json") == list.text)
                #expect(try !stage.exists("work/sweeps/lists/named"))
                let other = try Sweep::Sweep.List(parsing: Self.rows("c"))
                let replaced = "core@" + Swift.String(repeating: "c", count: 40)
                #expect(try await stage.run("sweep", "list", "--replace", replaced, "--named", "--sweeps", "s", "snapshot.json").out.hasSuffix("\n\(other.digest.hex)\n"))
                #expect(try stage.text("s/lists/named") == other.digest.hex + "\n")
            }

            @Test
            func `a list that cannot be read and a commit that is none are refused`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write(Self.rows("a"), to: "snapshot.json")
                for pair in ["core", "core@main", "core@\(Swift.String(repeating: "c", count: 40))@x"] {
                    #expect(try await stage.run("sweep", "list", "--replace", pair, "snapshot.json", exit: 2).err == "rule codes sweep list: --replace \(pair) is not name@commit\n")
                }
                #expect(try await stage.run("sweep", "list", "none.json", exit: 2).err.hasPrefix("rule codes sweep list: "))
                #expect(try !stage.exists("work"))
            }
        }
    }
#endif
