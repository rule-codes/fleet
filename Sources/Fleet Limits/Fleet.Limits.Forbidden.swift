#if Command
    internal import Fleet
    internal import Object_Code

    extension Fleet.Limits {
        package enum Forbidden: Hashable, Sendable, CaseIterable {
            case sleep
            case clock
            case date
            case random
            case socket
            case process
        }
    }

    extension Fleet.Limits.Forbidden {
        package init?(symbol: Swift.String) {
            switch `Object Code`.Hidden.act(symbol) {
            case .sleep: self = .sleep
            case .clock: self = .clock
            case .date: self = .date
            case .random: self = .random
            case .connection: self = .socket
            case .spawn: self = .process
            case .taskLocal, .global, .environment, .files, .listening, .signal, nil: return nil
            }
        }

        package var advice: Swift.String {
            switch self {
            case .sleep: "it sleeps: let the test advance a Clock.Test instead"
            case .clock: "it reads the real clock: give the code a Clock.Test"
            case .date: "it reads today's date: write the date in the test"
            case .random: "it draws unseeded random numbers: pass a generator with a fixed seed"
            case .socket: "it opens a socket: use the interface's test value"
            case .process: "it starts a process: use the interface's test value, or move it to the owner's Live Tests target"
            }
        }
    }
#endif
