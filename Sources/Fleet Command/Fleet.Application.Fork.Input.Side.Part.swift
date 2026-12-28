#if Command
    import Fleet
    import Fleet_Fork

    extension Fleet.Application.Fork.Input.Side {
        struct Part: Sendable {
            let numbers: [Swift.Int]
            let arguments: @Sendable (_ first: Swift.Int) -> [Swift.String]
        }
    }

    extension Fleet.Application.Fork.Input.Side.Part {
        func next(after answers: Fleet::Fleet.Fork.Input.Answers, of operations: Swift.Int) -> Swift.Int? {
            numbers.first { (answers.cases[$0]?.count ?? 0) < operations }
        }
    }
#endif
