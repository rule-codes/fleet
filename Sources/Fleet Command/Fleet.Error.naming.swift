#if Command
    import Fleet

    extension Fleet.Error {
        static func naming<Value, Failure: Swift.Error>(
            _ what: Swift.String,
            as kind: (Swift.String) -> Self = Self.filesystem,
            trying body: () throws(Failure) -> Value
        ) throws(Self) -> Value {
            do throws(Failure) {
                return try body()
            } catch {
                throw kind("\(what): \(error)")
            }
        }
    }
#endif
