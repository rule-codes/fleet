#if Command
    import Command
    import Console
    import JSON
    import Process
    import Fleet
    import Fleet_Readme
    import Time

    extension Fleet.Application.Answers {
        struct Row: Sendable, Equatable {
            let name: Swift.String
            let fault: Swift.String?
            let at: Swift.Int?

            init(name: Swift.String, fault: Swift.String? = nil, at: Swift.Int? = nil) {
                self.name = name
                self.fault = fault
                self.at = at
            }
        }
    }

    extension Fleet.Application.Answers.Row {
        func line(at now: Swift.Int) -> Swift.String {
            if let fault { return "no answer\t\(name)\t\(fault)" }
            guard let at, at >= 0 else { return "answers\t\(name)" }
            let minutes = at < now ? (now - at) / 60 : 0
            return "answers\t\(name)\t" + (minutes < 120 ? "\(minutes) minutes old" : "\(minutes / 60) hours old")
        }
    }
#endif
