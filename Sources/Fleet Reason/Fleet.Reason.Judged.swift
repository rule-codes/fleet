#if Command
    package import Source
    package import Source_Identity
    package import Fleet

    extension Fleet.Reason {
        package struct Judged {
            package let counted: [Fleet.Reason]
            package let refused: [(reason: Fleet.Reason, fault: Fault)]
        }
    }

    extension Fleet.Reason.Judged {
        package init(_ reasons: [Fleet.Reason], at places: Swift.Set<Source::Source.Identity>, faults: [Source::Source.Identity: Fleet.Reason.Fault] = [:]) {
            var counted: [Fleet.Reason] = []
            var refused: [(reason: Fleet.Reason, fault: Fleet.Reason.Fault)] = []
            for reason in reasons {
                if let fault = reason.fault(at: places) { refused.append((reason, faults[reason.place] ?? fault)) } else { counted.append(reason) }
            }
            self.init(counted: counted, refused: refused)
        }

        package func joined(_ other: Self) -> Self {
            .init(counted: counted + other.counted, refused: refused + other.refused)
        }

        package func reason(at place: Source::Source.Identity) -> Fleet.Reason? {
            counted.first { $0.place == place }
        }

        package func fault(at place: Source::Source.Identity) -> Fleet.Reason.Fault? {
            guard reason(at: place) == nil else { return nil }
            let exact = refused.first { $0.reason.place == place }
            return (exact ?? refused.first { $0.fault == .changed && $0.reason.place.name == place.name })?.fault
        }

        package func said(at place: Source::Source.Identity) -> Swift.String {
            if let reason = reason(at: place) { return "\(reason.claim.spelled): \(reason.text)" }
            return fault(at: place).map { "a reason that does not count: \($0.spelled)" } ?? "no reason"
        }

        package var summary: Swift.String {
            let causes = Fleet.Reason.Fault.allCases.compactMap { fault in
                let count = refused.count { $0.fault == fault }
                return count == 0 ? nil : "\(count): \(fault.spelled)"
            }
            return "reasons that count: \(counted.count); that do not: \(refused.count)" + (causes.isEmpty ? "" : " (\(causes.joined(separator: "; ")))")
        }
    }
#endif
