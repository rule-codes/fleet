#if Command
    package import Git
    package import JSON
    internal import Package_Manager
    package import Package_Manager_Model
    import Product_Macro
    package import Fleet

    extension Fleet.Composition {
        @Memberwise
        package struct Result: Swift.Sendable, Swift.Equatable {
            package var name: Package.Name
            package var sha: Git::Git.Object.ID?
            package var platform: Swift.String
            package var state: State
            package var detail: Swift.String
            package var tests: Swift.Int?
        }
    }

    extension Fleet.Composition.Result: JSON.Coded {
        package static var coder: Coder { Coder() }
    }

    extension Fleet.Composition.Result.Coder {
        package typealias Input = JSON.Span.Stream
        package typealias Output = Fleet.Composition.Result
        package typealias Failure = JSON.Error

        package var shape: JSON.Shape { object.shape }

        package func parse(_ input: inout JSON.Span.Stream) throws(JSON.Error) -> Fleet.Composition.Result {
            let (name, sha, platform, state, detail, tests) = try object.parse(&input)
            guard let state = Fleet.Composition.Result.State(rawValue: state) else {
                throw .typeMismatch(expected: "a state", got: state)
            }
            return Fleet.Composition.Result(
                name: .init(_unchecked: name),
                sha: Git::Git.Object.ID(rawValue: sha),
                platform: platform,
                state: state,
                detail: detail,
                tests: tests
            )
        }

        package func serialize(
            _ output: borrowing Fleet.Composition.Result,
            into buffer: inout Buffer
        ) throws(JSON.Error) {
            let result = copy output
            try object.serialize(
                ("\(result.name)", result.sha?.description ?? "", result.platform, result.state.rawValue, result.detail, result.tests),
                into: &buffer
            )
        }
    }
#endif
