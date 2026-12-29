#if Command
    public import Fleet
    internal import Lint
    internal import Tagged

    extension Fleet.Policy {
        public enum Subject: Sendable, Hashable, CaseIterable {
            case compound
            case dependency
            case emptiness
            case existential
            case file
            case foundation
            case framework
            case lock
            case mutex
            case raw
            case sleep
            case type
            case xctest
        }
    }

    extension Fleet.Policy {
        public func tokens(on subject: Subject) -> Swift.Set<Swift.String> {
            Swift.Set((subjects[subject] ?? []).map(\.underlying))
        }
    }
#endif
