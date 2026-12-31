#if Command
    import Fleet
    import JSON

    extension JSON.Coded {
        func written() throws(Fleet::Fleet.Error) -> JSON {
            try Fleet::Fleet.Error.configuring("\(Self.self) is not written as JSON") { () throws(JSON.Error) in
                try json
            }
        }
    }
#endif
