#if Command
    import Rule
    import Version

    extension Rule.Application.Release {
        struct Answer: Swift.Sendable, Swift.Equatable {
            let name: Swift.String
            let earlier: Version.Semantic
            let step: Step
            let reason: Swift.String
        }
    }

    extension Rule.Application.Release.Answer {
        enum Step: Swift.Sendable, Swift.Equatable {
            case stays
            case last
            case middle
            case unread
        }

        var version: Version.Semantic? {
            switch step {
            case .stays, .unread: nil
            case .last: earlier.bumped.patch
            case .middle: earlier.phase == .initial ? earlier.bumped.minor : earlier.bumped.major
            }
        }

        var line: Swift.String? {
            switch step {
            case .stays: nil
            case .unread: "\(name)\t\(earlier)\tcannot be decided\t\(reason)"
            case .last, .middle: "\(name)\t\(earlier)\t\(version?.description ?? "")\t\(reason)"
            }
        }

        static func answers(
            for packages: [Rule.Application.Release.Candidate],
            relation: (_ package: Swift.String, _ taken: Swift.String) -> Rule.Application.Release.Relation
        ) throws(Rule::Rule.Error) -> [Self] {
            let named = Swift.Dictionary(packages.map { ($0.name, $0) }, uniquingKeysWith: { first, _ in first })
            let order = try Rule.Application.Release.Derived.order(named.keys.sorted(), takes: named.mapValues(\.takes))
            var answers: [Swift.String: Self] = [:]
            for name in order {
                guard let package = named[name] else { continue }
                answers[name] = answer(for: package, above: answers, relation: relation)
            }
            return order.compactMap { answers[$0] }
        }

        private static func answer(
            for package: Rule.Application.Release.Candidate,
            above answers: [Swift.String: Self],
            relation: (_ package: Swift.String, _ taken: Swift.String) -> Rule.Application.Release.Relation
        ) -> Self {
            func answer(_ step: Step, _ reason: Swift.String) -> Self {
                .init(name: package.name, earlier: package.version, step: step, reason: reason)
            }
            if case .breaking(let reason) = package.change { return answer(.middle, reason) }
            let taken = package.takes.sorted().compactMap { answers[$0] }
            var hidden: [Swift.String] = []
            var unread: [Swift.String] = []
            for broken in taken where broken.step == .middle {
                switch relation(package.name, broken.name) {
                case .shown(let how): return answer(.middle, "\(broken.name) breaks, and \(how)")
                case .hidden: hidden.append(broken.name)
                case .unread(let why): unread.append("\(broken.name) breaks, and \(why)")
                }
            }
            if case .unread(let why) = package.change { return answer(.unread, why) }
            unread += taken.filter { $0.step == .unread }.map { "\($0.name), which it takes, cannot be decided" }
            guard unread.isEmpty else { return answer(.unread, unread.joined(separator: "; ")) }
            if !hidden.isEmpty { return answer(.last, "it names \(hidden.joined(separator: ", ")), which breaks and which its public interface does not show") }
            if case .other(let reason) = package.change { return answer(.last, reason) }
            return answer(.stays, "nothing changed")
        }
    }
#endif
