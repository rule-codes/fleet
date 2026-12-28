#if Command
    import Command
    import Fleet
    import Fleet_Command

    if Runner.invoked {
        Runner.main()
    } else {
        Fleet.Application.Version.follow()
        await Command.main(Fleet.Application.Program.self, initial: .codes(.init(Fleet.Application.Lint())))
    }
#else
    fatalError("rule was built without its command: build it with --traits Command")
#endif
