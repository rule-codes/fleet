#if Command
    import Product_Macro
    import Fleet

    extension Fleet.Application.Sweep.Container {
        @Memberwise
        package struct Room: Swift.Sendable, Swift.Equatable {
            package var memory: Swift.Int
            package var total: Swift.Int
        }
    }

    extension Fleet.Application.Sweep.Container.Room {
        package init?(meminfo: Swift.String) {
            func kilobytes(_ field: Swift.String) -> Swift.Int? {
                let line = meminfo.split(separator: "\n").first { $0.hasPrefix("\(field):") }
                return line?.split(whereSeparator: \.isWhitespace).dropFirst().first.flatMap { Swift.Int($0) }
            }
            guard let machine = kilobytes("MemTotal"), machine > 0 else { return nil }
            let memory = machine / 6 * 5
            let (total, isOver) = memory.addingReportingOverflow(kilobytes("SwapTotal") ?? 0)
            guard !isOver else { return nil }
            self.init(memory: memory, total: total)
        }
    }
#endif
