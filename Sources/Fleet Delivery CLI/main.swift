#if Command && !os(Windows)
    import Byte
    import Console
    import Environment
    import Process
    import Process_Current
    import Fleet
    import Fleet_Delivery
    import Fleet_Hook
    import Thread
    import Time

    let home = Environment.read("HOME") ?? "/"
    let arguments = Swift.Array(CommandLine.arguments.dropFirst())
    if arguments.first == "hook" {
        Task { @concurrent in
            await Thread.Timeout.pause(.seconds(4))
            print(Fleet.Hook.Answer.noted(Fleet.Delivery.Hook.unreached([])).text, terminator: "")
            Console.Output.flush()
            Process.Exit.now(0)
        }
    }
    let root = Fleet.Delivery.Store.root(stated: Environment.read("GUIDANCE_DELIVERY_HOME"), home: home)
    let address = Fleet.Delivery.Host.address(stated: Environment.read("RULE_GUIDANCE"))
    let hook = Fleet.Delivery.Hook(store: .init(root: root, now: Time.Instant.realtime), home: home) { query, limit in
        Fleet.Delivery.Host.ask(address + "?" + query, within: limit, by: "/usr/bin/curl")
    }
    let outcome = Fleet.Delivery.Program(hook: hook).run(arguments) {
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
