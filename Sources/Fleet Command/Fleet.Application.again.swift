#if Command
    import Console
    package import Process
    import Fleet
    import Fleet_Sweep

    extension Fleet.Application {
        static func again<Output, Failure: Swift.Error>(
            _ run: () throws(Failure) -> Output,
            ended: (Output) throws(Failure) -> (status: Process.Status, said: Swift.String)
        ) throws(Failure) -> Output {
            var output = try run()
            for _ in 1...3 {
                let (status, said) = try ended(output)
                guard status == .signaled(signal: 11) || status == .exited(code: 139), Fleet::Fleet.Sweep.Outage.isManagerCrash(said) else { break }
                Console.Output.error("rule: SwiftPM crashed in libdispatch (rule-codes/toolchain-issues#208); once more\n")
                output = try run()
            }
            return output
        }

        package static func spawn(_ configuration: Process.Spawn.Configuration) throws(Process.Error) -> Process.Output {
            try again { () throws(Process.Error) -> Process.Output in
                try Process.Spawn.run(configuration)
            } ended: { (output: Process.Output) throws(Process.Error) -> (status: Process.Status, said: Swift.String) in
                (output.status, "\(output.error)\n\(output.output)")
            }
        }
    }
#endif
