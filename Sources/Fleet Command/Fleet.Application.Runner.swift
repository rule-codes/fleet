#if Command
    import Console
    import Environment
    import Lint
    import Lint_Engine
    import Process
    import Process_Current
    import Fleet
    import Fleet_Linter_Catalog
    import Fleet_Policy
    import Fleet_Source

    extension Fleet.Application {
        enum Runner {}
    }

    extension Fleet.Application.Runner {
        static func isInvoked(as arguments: [Swift.String]) -> Swift.Bool {
            guard let first = arguments.first else { return false }
            let name = first.split(separator: "/").last.map(Swift.String.init) ?? first
            return name.hasPrefix(Fleet.Source.Application.Executable.runner)
        }

        static func main(_ arguments: [Swift.String]) {
            let standing = Fleet.Repository.Standing(environment: { Environment.read($0) })
            let repository = Environment.read(Fleet.Repository.Coordinate.variable)
                .flatMap { Fleet.Repository.Slug($0) }
                .flatMap { Fleet.Repository.Coordinate($0, kind: Fleet.Kind(name: standing.kind)) }
            let bundles = Fleet::Fleet.Policy.current.bundles { Environment.read($0) }
            let arguments = [Swift.String](arguments.dropFirst())
            guard arguments.first == Fleet.Catalog.option else {
                Lint.run(bundles: bundles)
                return
            }
            do throws(Fleet.Error) {
                let request = try Fleet.Catalog.Request(arguments: [Swift.String](arguments.dropFirst()))
                guard let bundle = bundles[.init(request.bundle)] else {
                    throw .configuration("this runner does not bake bundle '\(request.bundle)'")
                }
                let catalog = Fleet.Catalog(bundle, in: repository.map { .init($0, standing: standing) }, stated: Fleet.Catalog.stated)
                if request.brief {
                    for line in catalog.brief(of: request.bundle, for: request.kinds) { print(line) }
                    return
                }
                print(catalog.summary(of: request.bundle, for: request.kinds.first))
                print("")
                for line in catalog.lines(for: request.kinds.first) { print(line) }
            } catch {
                Console.Output.error("\(error)\n")
                Process.Exit.normal(1)
            }
        }
    }
#endif
