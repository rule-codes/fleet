#if Command
    import Fleet_Command_Test_Support
    import JSON
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Moved {
        @Suite struct Test {
            @Test
            func `a head the census holds at another commit or not at all moved, compared without case`() throws {
                let pushed = try JSON.parse(#"[{"name":"a","owner":"o","sha":"1"},{"name":"B","owner":"o","sha":"2"},{"name":"c","owner":"o","sha":"3"}]"#)
                let held = try JSON.parse(#"{"reader":3,"heads":{"o/a":"1","O/b":"9"}}"#)
                #expect(Fleet.Application.Sweep.Moved.names(pushed: pushed, held: held) == ["o/B", "o/c"])
            }

            @Test
            func `without what the census holds every head moved`() throws {
                let pushed = try JSON.parse(#"[{"name":"a","owner":"o","sha":"1"}]"#)
                #expect(Fleet.Application.Sweep.Moved.names(pushed: pushed, held: nil) == ["o/a"])
            }

            @Test
            func `the step outputs give the count and the names`() {
                #expect(Fleet.Application.Sweep.Moved.lines(["o/a", "o/b"]) == "count=2\nnames=[\"o/a\",\"o/b\"]\n")
                #expect(Fleet.Application.Sweep.Moved.lines([]) == "count=0\nnames=[]\n")
            }

            #if !os(Windows)
                @Test(.hang)
                func `the command counts the moved repositories and adds the step outputs to what the file holds`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.write(#"[{"name":"a","owner":"o","sha":"1"},{"name":"b","owner":"o","sha":"2"}]"#, to: "work/heads.json")
                    try stage.write(#"{"reader":3,"heads":{"o/a":"1"}}"#, to: "held.json")
                    let all = try await stage.run("sweep", "moved")
                    #expect(all.out == "2 repositories differ from what the census holds\n")
                    let some = try await stage.run("sweep", "moved", "--held", "held.json", "--output", "outputs")
                    #expect(some.out == "1 repositories differ from what the census holds\n")
                    #expect(try stage.text("outputs") == "count=1\nnames=[\"o/b\"]\n")
                    _ = try await stage.run("sweep", "moved", "--output", "outputs")
                    #expect(try stage.text("outputs") == "count=1\nnames=[\"o/b\"]\ncount=2\nnames=[\"o/a\",\"o/b\"]\n")
                }

                @Test(.hang)
                func `heads that cannot be read are an error, and heads that are no list name nothing`() async throws {
                    let stage = try Fleet.Application.Stage()
                    let ended = try await stage.run("sweep", "moved", "--heads", "missing.json", exit: 2)
                    #expect(ended.out.isEmpty)
                    #expect(ended.err.hasPrefix("rule codes sweep moved: "))
                    #expect(Fleet.Application.Sweep.Moved.names(pushed: try JSON.parse("{}"), held: nil).isEmpty)
                }
            #endif
        }
    }
#endif
