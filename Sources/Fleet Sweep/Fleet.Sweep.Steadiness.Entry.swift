#if Command
    import JSON
    internal import Fleet

    extension Fleet.Sweep.Steadiness {
        struct Entry: Swift.Sendable, Swift.Equatable {
            let name: Swift.String
            var key = ""
            var inputs: [Swift.String] = []
            var passed = false
            var failed: Swift.Set<Swift.String> = []
            var unstable: Swift.Set<Swift.String> = []
            var outages = 0

            init(name: Swift.String) {
                self.name = name
            }
        }
    }

    extension Fleet.Sweep.Steadiness.Entry {
        init?(_ json: JSON) {
            self.init(name: Swift.String(json["name"]))
            guard !name.isEmpty else { return nil }
            key = Swift.String(json["key"])
            inputs = Fleet.Sweep.items(json["inputs"]).map { Swift.String($0) }
            passed = Swift.Bool(json["passed"]) == true
            failed = Swift.Set(Fleet.Sweep.items(json["failed"]).map { Swift.String($0) })
            unstable = Swift.Set(Fleet.Sweep.items(json["unstable"]).map { Swift.String($0) })
            outages = Fleet.Sweep.count(json["outages"])
        }

        var json: JSON {
            .object([
                ("name", .string(name)),
                ("key", .string(key)),
                ("inputs", .array(inputs.map(JSON.string))),
                ("passed", .bool(passed)),
                ("failed", .array(failed.sorted().map(JSON.string))),
                ("unstable", .array(unstable.sorted().map(JSON.string))),
                ("outages", .number(outages)),
            ])
        }

        mutating func forget() {
            unstable = []
        }

        mutating func start(_ key: Swift.String, inputs: [Swift.String]) {
            self.key = key
            self.inputs = inputs
            passed = false
            failed = []
        }

        mutating func unite(_ other: Self) {
            unstable.formUnion(other.unstable)
            guard key == other.key else { return }
            passed = passed || other.passed
            failed.formUnion(other.failed)
            if passed { unstable.formUnion(failed) }
        }
    }
#endif
