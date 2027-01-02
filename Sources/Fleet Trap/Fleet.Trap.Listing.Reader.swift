#if Command
    internal import Path
    package import Fleet
    package import Fleet_Reason

    extension Fleet.Trap.Listing {
        package struct Reader {
            private var gathering = Gathering()
            private var texts: [Fleet.Trap.File: Fleet.Trap.Text] = [:]

            package init() {}
        }
    }

    extension Fleet.Trap.Listing.Reader {
        package mutating func add(_ module: Fleet.Trap.Module) {
            Fleet.Trap.deep { gathering.gather(module) }
            for file in module.files { texts[.init(package: module.package, path: file.path)] = .init(file.text) }
        }

        package func listing(reasons: [Swift.String: [Fleet.Reason]] = [:], exposed: Swift.Set<Swift.String> = []) -> Fleet.Trap.Listing {
            Fleet.Trap.deep { .init(gathering, texts: texts, reasons: reasons, exposed: exposed) }
        }
    }
#endif
