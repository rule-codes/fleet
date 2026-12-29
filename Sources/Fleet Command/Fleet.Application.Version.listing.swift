#if Command
    import Fleet
    import Fleet_Compare

    extension Fleet.Application.Version {
        static func listing(
            at commit: Swift.String,
            in bare: Swift.String,
            engine: Swift.String,
            until end: Swift.ContinuousClock.Instant
        ) async throws(Fleet::Fleet.Error) -> Swift.String {
            let own = try await tree(at: commit, in: bare, until: end)
            guard !engine.isEmpty else { return own }
            let resolved = try await Fleet.Application.Sweep.step(["git", "-C", bare, "show", "\(commit):Package.resolved"], until: end)
            guard resolved.code == 0 else { throw .process("rule at \(commit) states no pin of \(engine): \(resolved.err)") }
            let pins = try Fleet::Fleet.Compare.Pins(json: resolved.out)
            guard let pin = pins.pins.first(where: { $0.key.name == engine }) else {
                throw .configuration("Package.resolved at \(commit) pins no \(engine)")
            }
            let held = "\(bare).engine"
            let address = "https://github.com/\(pin.key.owner)/\(pin.value.checkout)"
            for arguments in [
                ["init", "-q", "--bare", held],
                ["-C", held, "fetch", "-q", "--depth", "1", address, "\(pin.value.revision)"],
            ] {
                let ran = try await Fleet.Application.Sweep.step(["git"] + arguments, until: end)
                guard ran.code == 0 else { throw .process("\(engine) at \(pin.value.revision) could not be fetched: \(ran.err)") }
            }
            return own + (try await tree(at: "\(pin.value.revision)", in: held, until: end))
        }

        private static func tree(
            at commit: Swift.String,
            in bare: Swift.String,
            until end: Swift.ContinuousClock.Instant
        ) async throws(Fleet::Fleet.Error) -> Swift.String {
            let tree = try await Fleet.Application.Sweep.step(
                ["git", "-C", bare, "ls-tree", "-r", commit, "--", "Sources", "Package.swift"],
                until: end
            )
            guard tree.code == 0 else { throw .process("rule's tree could not be read: \(tree.err)") }
            return tree.out
        }
    }
#endif
