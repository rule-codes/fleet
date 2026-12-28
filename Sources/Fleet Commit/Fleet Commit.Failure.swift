extension `Fleet Commit` {
    enum Failure: Swift.Error {
        case tool(any Swift.Error)
    }
}

extension `Fleet Commit`.Failure: Swift.CustomStringConvertible {
    var description: Swift.String {
        switch self {
        case .tool(let error): "\(error)"
        }
    }
}
