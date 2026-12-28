#if Command
    import Console
    import Rule

    extension Rule.Application.Sweep {
        static func git(_ arguments: [Swift.String]) async throws(Rule::Rule.Error) -> Swift.Int {
            let ran = try await Rule.Application.Sweep.Lint.run(["git"] + arguments)
            Console.Output.error(ran.err)
            return ran.code
        }
    }
#endif
