#if Command
    import Console
    import Fleet

    extension Fleet.Application.Sweep {
        static func git(_ arguments: [Swift.String]) async throws(Fleet::Fleet.Error) -> Swift.Int {
            let ran = try await Fleet.Application.Sweep.Lint.run(["git"] + arguments)
            Console.Output.error(ran.err)
            return ran.code
        }
    }
#endif
