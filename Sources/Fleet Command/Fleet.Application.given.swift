#if Command
    import Fleet

    extension Fleet.Application {
        static func given<Value>(_ result: Swift.Result<Value, Fleet::Fleet.Error>) throws(Fleet::Fleet.Error) -> Value {
            switch result {
            case .success(let value): return value
            case .failure(let error): throw error
            }
        }
    }
#endif
