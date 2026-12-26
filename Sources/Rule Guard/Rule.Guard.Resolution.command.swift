#if Command && !os(Windows)
    import Git_Command
    import Package_Manager_Model
    import Rule
    import Rule_Shell

    extension Rule.Guard.Resolution {
        static func reason(_ run: Rule.Shell.Run, shell: Rule.Shell) -> Swift.String? {
            if run.tool == "swift", let command = Package.Command(words: ["swift"] + run.arguments), command.movesNamedPin {
                return "`swift package \(command.subcommand) <name>` moves one package's pin on its own. " + advice
            }
            let writes = shell.writes(of: run).filter { !isOutput($0.path) }
            for write in writes where Rule.Shell.name(of: write.path) == "Package.resolved" {
                if let reason = reason(write) { return reason }
            }
            guard ["sed", "gsed", "perl"].contains(run.tool),
                writes.contains(where: { Package.Manifest.isFileName(Rule.Shell.name(of: $0.path)) }),
                run.arguments.contains(where: { Substitution(tool: run.tool).replacements(in: $0).contains { Substitution.pins(in: $0) > 0 } })
            else { return nil }
            return pinned
        }

        private static func reason(_ write: Rule.Shell.Write) -> Swift.String? {
            switch write.manner {
            case .changed: written
            case .placed: Rule.Guard.Placement.root(write.path) == nil ? nil : written
            case .restored(from: let source):
                "restoring Package.resolved from \(source.rawValue) puts older pins back by hand; "
                    + "`git restore Package.resolved` returns it to what HEAD holds. " + advice
            case .forced: "this repository's .gitignore keeps Package.resolved out: it is a library. " + advice
            case .removed, .patched, .guessed: nil
            }
        }
    }
#endif
