extension Fleet.Error {
    package static func naming<Value, Failure: Swift.Error>(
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

    package static func configuring<Value, Failure: Swift.Error>(
        _ what: Swift.String,
        trying body: () throws(Failure) -> Value
    ) throws(Self) -> Value {
        try naming(what, as: Self.configuration, trying: body)
    }

    package static func measuring<Value, Failure: Swift.Error>(
        _ what: Swift.String,
        trying body: () throws(Failure) -> Value
    ) throws(Self) -> Value {
        try naming(what, as: Self.unmeasured, trying: body)
    }
}
