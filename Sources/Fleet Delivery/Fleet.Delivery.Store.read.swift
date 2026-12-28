#if Command && !os(Windows)
    import File_System
    package import Guidance
    internal import Fleet
    import Fleet_Checkout
    import Fleet_Checkout_Answer
    import Fleet_Shell

    extension Fleet.Delivery.Store {
        func answer(_ query: Swift.String, ask: ((Swift.String) -> Swift.String?)?, isMarking: Swift.Bool) -> Kept? {
            let file = file("answers", Fleet.Delivery.digest(query) + ".json")
            let kept = Fleet.Shell.Disk.text(file).flatMap(Self.read)
            let age = age(file)
            if let kept, let age, age < .seconds(3_600) { return Kept(answer: kept, age: nil) }
            if let ask, isOlder(self.file("silent"), than: .seconds(60)) {
                if let text = ask(query), let answer = Self.read(text) {
                    write(text, file)
                    return Kept(answer: answer, age: nil)
                }
                if isMarking { write("", self.file("silent")) }
            }
            return kept.map { Kept(answer: $0, age: age) }
        }

        private static func read(_ text: Swift.String) -> Fleet.Checkout.Answer? {
            do throws(Fleet.Error) {
                let answer = try Fleet.Checkout.Answer(text)
                return answer.release == nil || answer.parts.contains { $0.id.isEmpty } ? nil : answer
            } catch {
                return nil
            }
        }

        package func current(_ part: Guidance.Fitting) -> Guidance.Fitting {
            let folder = path("texts", Fleet.Delivery.digest(part.id))
            let now = Fleet.Shell.Disk.text(File.Path(checking: folder + "/now"))
            if now != part.text {
                if let now { write(now, File.Path(checking: folder + "/before")) }
                write(part.text, File.Path(checking: folder + "/now"))
            }
            guard Fleet.Shell.Disk.text(File.Path(checking: folder + "/refused")) == part.version,
                let before = Fleet.Shell.Disk.text(File.Path(checking: folder + "/before"))
            else { return part }
            return Guidance.Fitting(id: part.id, text: before, facts: part.facts)
        }

        package func back(_ id: Swift.String) -> Swift.String? {
            let folder = path("texts", Fleet.Delivery.digest(id))
            guard let now = Fleet.Shell.Disk.text(File.Path(checking: folder + "/now")),
                let before = Fleet.Shell.Disk.text(File.Path(checking: folder + "/before"))
            else { return nil }
            write(Guidance.Fitting(id: id, text: now, facts: []).version, File.Path(checking: folder + "/refused"))
            return Guidance.Fitting(id: id, text: before, facts: []).version
        }
    }
#endif
