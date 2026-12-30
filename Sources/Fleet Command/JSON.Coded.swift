#if Command
    import Fleet
    import JSON

    extension JSON.Coded {
        func written() throws(Fleet::Fleet.Error) -> JSON {
            try Fleet::Fleet.Error.naming("\(Self.self) is not written as JSON", as: Fleet::Fleet.Error.configuration) { () throws(JSON.Error) in
                try json
            }
        }
    }
#endif
