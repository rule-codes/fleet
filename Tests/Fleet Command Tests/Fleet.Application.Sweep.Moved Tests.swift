#if Command
    import JSON
    import Fleet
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
        }
    }
#endif
