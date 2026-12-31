#if Command
    internal import Source
    internal import Source_Swift
    internal import Source_Swift_Conformance
    import Command
    import Console
    import File_System
    import JSON
    import Process
    import Fleet
    import Fleet_Counted
    internal import Package

    extension Fleet.Application.Conformances {
        struct Target {
            let library: Fleet::Fleet.Counted.Manifest.Library
            let reading: Source::Source.Swift.Conformance.Reading
            let files: [File.Path]
        }
    }

    extension Fleet.Application.Conformances.Target {
        var module: Swift.String { Package::Package.Module(of: library.target).name }
    }
#endif
