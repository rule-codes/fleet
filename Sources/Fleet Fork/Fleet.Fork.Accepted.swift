#if Command
    package import Fleet
    import Fleet_Composition
    import Fleet_Sweep

    extension Fleet.Fork {
        package struct Accepted: Swift.Sendable, Swift.Hashable {
            package var differences: [Difference]

            package init(differences: [Difference] = []) {
                self.differences = differences
            }
        }
    }

    extension Fleet.Fork.Accepted {
        package init(stated: [Swift.String]) {
            self.init(differences: zip(1..., stated).map { number, text in Fleet.Fork.Difference(stated: text, number: number) })
        }

        package var faulty: [Fleet.Fork.Difference] {
            differences.filter { $0.fault != nil }
        }

        package var fallbacks: [Fleet.Fork.Difference] {
            differences.filter { $0.kind == .fallback }
        }

        package func excuses(
            _ failed: [Swift.String],
            exit code: some Swift.BinaryInteger,
            log: Swift.String,
            on platform: Fleet.Fork.Difference.Platform
        ) -> Swift.Bool {
            guard code == 1, !failed.isEmpty, Fleet.Composition.Log.completed(log) else { return false }
            let reason = Fleet.Sweep.Reason(log: log)
            guard reason.error == nil, reason.trap == nil, reason.failures <= failed.count else { return false }
            return lists(failed, on: platform)
        }

        package func lists(_ failed: [Swift.String], on platform: Fleet.Fork.Difference.Platform) -> Swift.Bool {
            guard !failed.isEmpty else { return false }
            let gaps = failed.map { Fleet.Fork.Oracle.Gap(kind: .test, symbol: Fleet.Fork.Oracle.Listing.dotted($0), message: "") }
            return review(gaps, on: platform).unlisted.isEmpty
        }

        package func review(
            _ gaps: [Fleet.Fork.Oracle.Gap],
            on platform: Fleet.Fork.Difference.Platform = .current
        ) -> Fleet.Fork.Review<Fleet.Fork.Oracle.Gap> {
            Fleet.Fork.Review(
                gaps: gaps,
                differences: differences.filter { $0.kind?.oracle == true && $0.holds(on: platform) },
                kind: { Fleet.Fork.Difference.Kind($0.kind) },
                subjects: Fleet.Fork.Difference.subjects
            )
        }

        package func review(
            _ gaps: [Fleet.Fork.Input.Gap],
            on platform: Fleet.Fork.Difference.Platform = .current
        ) -> Fleet.Fork.Review<Fleet.Fork.Input.Gap> {
            Fleet.Fork.Review(
                gaps: gaps,
                differences: differences.filter { $0.kind == .input && $0.holds(on: platform) },
                kind: { _ in .input },
                subjects: { $0.cause.isEmpty ? [] : [$0.cause] }
            )
        }

        package func review(
            _ gaps: [Fleet.Fork.Surface.Gap],
            on platform: Fleet.Fork.Difference.Platform = .current
        ) -> Fleet.Fork.Review<Fleet.Fork.Surface.Gap> {
            Fleet.Fork.Review(
                gaps: gaps,
                differences: differences.filter { $0.kind?.surface == true && $0.holds(on: platform) },
                kind: { Fleet.Fork.Difference.Kind($0.kind) },
                subjects: Fleet.Fork.Difference.subjects
            )
        }
    }
#endif
