#if Command
    import Command
    import Console
    import File_System
    import JSON
    import Process
    import Fleet
    import Fleet_Conformance
    import Fleet_Counted
    internal import Package

    extension Fleet.Application.Conformances {
        struct Target {
            let library: Fleet::Fleet.Counted.Manifest.Library
            let reading: Fleet::Fleet.Conformance.Reading
            let files: [File.Path]
        }
    }

    extension Fleet.Application.Conformances.Target {
        var module: Swift.String { Package::Package.Module(of: library.target).name }
    }
#endif
