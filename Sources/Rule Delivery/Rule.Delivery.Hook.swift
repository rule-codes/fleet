#if Command && !os(Windows)
    import Cardinal
    import File_System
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

            case "PreToolUse": return written(call, session: session)
            default: return nil
            }
        }

        func works(_ call: Rule.Hook.Call) -> [Rule.Delivery.Work] {
            let folder = call.folder ?? File.Directory("/")
            switch call.tool {
            case "Write", "Edit", "MultiEdit":
                return Rule.Delivery.Work.written(call.text("file_path").map { [shell.absolute($0, in: folder)] } ?? [], origins: [])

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
                return Rule.Delivery.Work.written(writes.map(\.path), origins: runs.compactMap { .init($0, shell: shell) })

            default: return []
            }
        }

        static func texts(_ call: Rule.Hook.Call) -> [Swift.String] {
            switch call.tool {
            case "Write": [call.text("content")].compactMap(\.self)
            case "Edit": [call.text("new_string")].compactMap(\.self)
            case "MultiEdit": call.input["edits"].array?.compactMap { Swift.String($0["new_string"] as JSON?) } ?? []
            default: []
            }
        }

        private func texts(_ work: Rule.Delivery.Work, call: Rule.Hook.Call) -> [Swift.String] {
            let present = work.files.map { Rule.Shell.Disk.text(File.Path(checking: $0)) }
            let command = present.contains(nil) ? call.text("command") : nil
            return Self.texts(call) + present.compactMap(\.self) + [command].compactMap(\.self)
        }

        private func written(_ call: Rule.Hook.Call, session: Swift.String) -> Rule.Hook.Answer? {
            let works = works(call)
            guard !works.isEmpty else { return nil }
            store.tidy()
            let agent = call.agent
            let found = found(works, call: call, session: session)
            let (held, cut) = held(found, session: session, agent: agent)
            let unjudged = found.unjudged.flatMap { store.first("not judged", session: session, agent: agent) ? $0 : nil }
            let short = found.short.filter { store.first("left out " + $0, session: session, agent: agent) }
            let left = short.isEmpty ? nil : "Left out, because its text is 40 characters or fewer: \(short.joined(separator: ", "))."
            let beyond = Self.beyond(found.past)
            guard held.isEmpty else {
                for one in held {
                    store.record(one.part.fitting, isDelivered: true)
                    for id in one.part.judgements + one.named.map(\.id) {
                        _ = store.first(Rule.Checkout.Answer.Part.key(judgement: id), session: session, agent: agent)
                    }
                }
                let unreached = found.missed.isEmpty ? nil : Self.unreached(found.missed)
                let notes = [Self.message(held, age: found.age), Self.more(cut), beyond, unjudged, left, unreached]
                return .denied(notes.compactMap(\.self).joined(separator: "\n\n"))
            }
            var absent: Swift.String?
            if found.isLate {
                absent = Self.unreached(found.missed)
            } else if !found.missed.isEmpty, store.first("notice", session: session, agent: agent) {
                absent = Self.missing
            }
            if absent != nil { store.record(Guidance.Fitting(id: "unknown", text: "", facts: []), isDelivered: false) }
            let notes = [absent, beyond, unjudged, left].compactMap(\.self)
            return notes.isEmpty ? nil : .noted(notes.joined(separator: "\n\n"))
        }

        private func held(_ found: Found, session: Swift.String, agent: Swift.String?) -> (held: [Held], cut: [Swift.String]) {
            let isShown = { store.had(Rule.Checkout.Answer.Part.key(judgement: $0), session: session, agent: agent) }
            var parts: [Rule.Checkout.Answer.Part] = []
            var cut: [Swift.String] = []
            for part in found.fresh {
                let texts = Held.all(parts + [part], named: found.named, isShown: isShown).flatMap(\.texts)
                guard cut.isEmpty, parts.isEmpty || texts.joined().count <= Rule.Delivery.limit else {
                    cut.append(part.id)
                    _ = store.first("owed " + part.id, session: session, agent: agent)
                    continue
                }
                guard store.first(part.key, session: session, agent: agent) else { continue }
                parts.append(part)
            }
            return (Held.all(parts, named: found.named, isShown: isShown), cut)
        }

        private func found(_ works: [Rule.Delivery.Work], call: Rule.Hook.Call, session: Swift.String) -> Found {
            var found = Found()
            let agent = call.agent
            let end = store.now() + Rule.Delivery.time
            for work in works {
                let query = work.checkout.query
                let left = end - store.now()
                let limit = Swift.min(left, Rule.Delivery.patience)
                let ask: ((Swift.String) -> Swift.String?)? = left > Rule.Delivery.least ? { self.ask($0, limit) } : nil
                guard let kept = store.answer(query, ask: ask, isMarking: left >= Rule.Delivery.patience) else {
                    found.isLate = found.isLate || left < Rule.Delivery.patience
                    if !found.missed.contains(work.name) { found.missed.append(work.name) }
                    continue
                }
                if let age = kept.age { found.age = Swift.max(found.age ?? .zero, age) }
                found.unjudged = found.unjudged ?? Rule.Checkout.Answer.Unjudged.message(kept.answer.unjudged, repository: work.checkout.repository)
                found.named += kept.answer.named
                if kept.answer.past != .zero, store.first("past " + query, session: session, agent: agent) { found.past.append(kept.answer.past) }
                found.short += kept.answer.parts.filter { $0.text.count <= 40 }.map(\.id).filter { !found.short.contains($0) }
                let long = kept.answer.parts.filter { $0.text.count > 40 }
                let brought = Rule.Checkout.Answer.Part.brought(long, by: texts(work, call: call)) {
                    store.had("owed " + $0.id, session: session, agent: agent)
                }
                for part in brought where !found.fresh.contains(where: { $0.id == part.id }) {
                    let current = part.showing(store.current(part.fitting))
                    if !store.had(current.key, session: session, agent: agent) { found.fresh.append(current) }
                }
            }
            return found
        }
    }
#endif
