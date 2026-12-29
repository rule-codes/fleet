#if Command
    import Fleet
    import JSON

    extension JSON {
        func rows(named name: Swift.String) -> [JSON]? {
            array ?? self[name].array
        }
    }

    extension JSON.Coded {
        func written() throws(Fleet::Fleet.Error) -> JSON {
            do throws(JSON.Error) { return try json } catch {
                throw .configuration("\(Self.self) is not written as JSON: \(error)")
            }
        }
    }
#endif
