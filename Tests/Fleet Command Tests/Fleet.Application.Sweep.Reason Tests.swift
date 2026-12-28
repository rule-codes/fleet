#if Command
    import Fleet
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Reason {
        @Suite struct Test {
            @Test
            func `a folder gives its results files by name, and a folder that does not exist gives none`() throws {
                let root = "/tmp/rule-reason-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
                defer { Fleet.Application.Sweep.remove(root) }
                try Fleet.Application.Allocations.create(root)
                for name in ["results-2.jsonl", "results-1.jsonl", "timing-1.json", "plan.json"] {
                    try Fleet.Application.Rename.write("", to: Fleet.Application.Compose.path("\(root)/\(name)"))
                }
                let files = try Fleet.Application.Sweep.Reason.files(["a.jsonl", "\(root)/", "\(root)/missing/"])
                #expect(files == ["a.jsonl", "\(root)/results-1.jsonl", "\(root)/results-2.jsonl"])
            }
        }
    }
#endif
