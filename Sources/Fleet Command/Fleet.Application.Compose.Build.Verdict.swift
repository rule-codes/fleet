#if Command
    import File_System
    import Package_Manager
    import Package_Manager_Model
    import Process
    internal import Fleet
    import Fleet_Composition

    extension Fleet.Application.Compose.Build {
        struct Verdict {
            var member: Package.Name
            var state: Fleet::Fleet.Composition.Result.State
            var detail: Swift.String
        }
    }
#endif
