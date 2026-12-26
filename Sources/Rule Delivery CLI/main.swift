#if Command && !os(Windows)
    import Byte
    import Console
    import Environment
    import Process
    import Process_Current
    import Rule
    import Rule_Delivery
    import Rule_Hook
    import Thread

    let home = Environment.read("HOME") ?? "/"
    let arguments = Swift.Array(CommandLine.arguments.dropFirst())
    if arguments.first == "hook" {
        Task { @concurrent in
            await Thread.Timeout.pause(.seconds(4))
            print(Rule.Hook.Answer.noted(Rule.Delivery.Hook.unreached([])).text, terminator: "")
            Console.Output.flush()
            Process.Exit.now(0)
        }
    }
    let hook = Rule.Delivery.Hook(store: .current(home: home), home: home, ask: Rule.Delivery.Host.ask)
    let outcome = Rule.Delivery.Program(hook: hook).run(arguments) {
        do throws(Console.Input.Error) {
            return try Console.Input.bytes()
        } catch {
            return []
        }
    }
    print(outcome.output, terminator: "")
    Console.Output.flush()
    Process.Exit.now(outcome.status)
#else
    fatalError("guidance-delivery was built without its command: build it with --traits Command on macOS or Linux")
#endif
