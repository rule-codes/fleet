#if Command && !os(Windows)
    import Byte
    import Console
    import Environment
    import File_System
    import Process
    import Process_Current
    import Fleet
    import Fleet_Guard
    import Fleet_Hook

    let program = Fleet.Guard.Program(home: Environment.read("HOME") ?? "/", folder: File.Directory(File.Path(checking: Environment.read("PWD") ?? "/") ?? "."))
    let outcome = program.run(Swift.Array(CommandLine.arguments.dropFirst())) {
        do throws(Console.Input.Error) {
            return try Console.Input.bytes()
        } catch {
            return []
        }
    }
    if !outcome.error.isEmpty { Console.Output.error(outcome.error) }
    print(outcome.output, terminator: "")
    Console.Output.flush()
    Process.Exit.now(outcome.status)
#else
    fatalError("write-guard was built without its command: build it with --traits Command on macOS or Linux")
#endif
