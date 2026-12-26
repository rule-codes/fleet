#if Command && !os(Windows)
    import Guidance
    import JSON
    package import Rule
    import Rule_Checkout
    import Rule_Checkout_Answer
    package import Rule_Hook
    import Rule_Shell
    import Time

    extension Rule.Delivery {
        package struct Hook {
            package let store: Store
            let shell: Rule.Shell
            package let ask: (Swift.String, Swift.Duration) -> Swift.String?

            package init(store: Store, home: Swift.String, ask: @escaping (Swift.String, Swift.Duration) -> Swift.String?) {
                self.store = store
                self.shell = Rule.Shell(home: home, following: .files)
                self.ask = ask
            }
        }
    }

    extension Rule.Delivery.Hook {
        package func answer(_ call: Rule.Hook.Call) -> Rule.Hook.Answer? {
            guard !store.isOff, let session = call.session else { return nil }
            switch call.event {
            case "PostCompact", "SessionStart":
                store.forget(session: session, agent: call.agent)
                return nil

            case "PreToolUse": return written(works(call), session: session, agent: call.agent)
            default: return nil
            }
        }

        func works(_ call: Rule.Hook.Call) -> [Rule.Checkout] {
            let folder = call.folder ?? "/"
            switch call.tool {
            case "Write", "Edit", "MultiEdit":
                return Rule.Checkout.written(call.text("file_path").map { [shell.absolute($0, in: folder)] } ?? [], origins: [])

            case "Bash":
                guard let command = call.text("command"), ["swift", "apply", "patch", "python", "ruby", "node"].contains(where: command.contains)
                else { return [] }
                let runs = shell.runs(command, in: folder)
                let writes = runs.flatMap(shell.writes).filter { write in
                    switch write.manner {
                    case .changed, .placed, .patched, .guessed: true
                    case .removed, .restored, .forced: false
                    }
                }
                return Rule.Checkout.written(writes.map(\.path), origins: runs.compactMap { .init($0, shell: shell) })

            default: return []
            }
        }

        private func written(_ works: [Rule.Checkout], session: Swift.String, agent: Swift.String?) -> Rule.Hook.Answer? {
            guard !works.isEmpty else { return nil }
            store.tidy()
            let found = found(works, session: session, agent: agent)
            var sent: [Guidance.Fitting] = []
            var size = 0
            for part in found.fresh {
                guard sent.isEmpty || size + part.text.count <= Rule.Delivery.limit else { break }
                guard store.first(part.id, session: session, agent: agent) else { continue }
                sent.append(part)
                size += part.text.count
            }
            let unjudged = found.unjudged.flatMap { store.first("not judged", session: session, agent: agent) ? $0 : nil }
            let short = found.short.filter { store.first("left out " + $0, session: session, agent: agent) }
            let left = short.isEmpty ? nil : "Left out, because its text is 40 characters or fewer: \(short.joined(separator: ", "))."
            guard sent.isEmpty else {
                for part in sent { store.record(part, isDelivered: true) }
                let unreached = found.missed.isEmpty ? nil : Self.unreached(found.missed)
                return .denied([Self.message(sent, age: found.age), unjudged, left, unreached].compactMap(\.self).joined(separator: "\n\n"))
            }
            var absent: Swift.String?
            if found.isLate {
                absent = Self.unreached(found.missed)
            } else if !found.missed.isEmpty, store.first("notice", session: session, agent: agent) {
                absent = Self.missing
            }
            if absent != nil { store.record(Guidance.Fitting(id: "unknown", text: "", facts: []), isDelivered: false) }
            let notes = [absent, unjudged, left].compactMap(\.self)
            return notes.isEmpty ? nil : .noted(notes.joined(separator: "\n\n"))
        }

        private func found(_ works: [Rule.Checkout], session: Swift.String, agent: Swift.String?) -> Found {
            var found = Found()
            let end = store.now() + Rule.Delivery.time
            for work in works {
                let left = end - store.now()
                let limit = Swift.min(left, Rule.Delivery.patience)
                let ask: ((Swift.String) -> Swift.String?)? = left > Rule.Delivery.least ? { self.ask($0, limit) } : nil
                guard let kept = store.answer(work.query, ask: ask, isMarking: left >= Rule.Delivery.patience) else {
                    found.isLate = found.isLate || left < Rule.Delivery.patience
                    if !found.missed.contains(work.name) { found.missed.append(work.name) }
                    continue
                }
                if let age = kept.age { found.age = Swift.max(found.age ?? .zero, age) }
                found.unjudged = found.unjudged ?? Rule.Checkout.Answer.Unjudged.message(kept.answer.unjudged, repository: work.repository)
                for part in kept.answer.parts {
                    if part.text.count <= 40 {
                        if !found.short.contains(part.id) { found.short.append(part.id) }
                    } else if !found.fresh.contains(where: { $0.id == part.id }), !store.had(part.id, session: session, agent: agent) {
                        found.fresh.append(store.current(part))
                    }
                }
            }
            return found
        }
    }
#endif
