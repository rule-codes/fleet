#if Command
    import JSON
    import Fleet
    import Fleet_Sweep
    import Sweep

    extension Fleet.Application.Sweep.Breaks {
        struct Written {
            let work: Swift.String
            let shard: Swift.Int
            private(set) var text = ""
            private(set) var count = 0

            init(work: Swift.String, shard: Swift.Int) {
                self.work = work
                self.shard = shard
            }
        }
    }

    extension Fleet.Application.Sweep.Breaks.Written {
        func keep(_ result: Fleet::Fleet.Sweep.Broken, of name: Swift.String, _ owner: Swift.String, in folder: Swift.String) throws(Fleet::Fleet.Error) {
            try Fleet.Application.Compose.make("\(work)/\(folder)/\(owner)")
            let json = try Fleet::Fleet.Error.configuring("the result of \(name) is not written as JSON") { () throws(JSON.Error) in try result.json }
            try Fleet.Application.Compose.write(json.serialize() + "\n", at: Fleet.Application.Sweep.Breaks.file(of: name, owner, in: "\(work)/\(folder)"))
        }

        mutating func add(_ check: Sweep::Sweep.Check) throws(Fleet::Fleet.Error) {
            text += try check.written().serialize() + "\n"
            count += 1
            try Fleet.Application.Compose.write(text, at: "\(work)/break-\(shard).jsonl")
        }
    }
#endif
