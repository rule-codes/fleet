#if Command
    package import Test
    package import Test_Apple_Stream
    import Product_Macro
    package import Fleet

    extension Fleet.Limits {
        @Memberwise
        package struct Finding: Hashable, Sendable {
            package let code: Code
            package let subject: Swift.String
            package let place: Test::Test.Apple.Stream.Place?
            package let advice: Swift.String
        }
    }

    extension Fleet.Limits.Finding {
        package init(_ test: Test::Test.Apple.Stream.Function, _ verdict: Fleet.Limits.Verdict) {
            let limit = Fleet.Limits.spelled(Fleet.Limits.test)
            let advice =
                switch verdict {
                case .slow(let processor):
                    "uses \(Fleet.Limits.spelled(processor)) of processor time, over the limit of \(limit): test a smaller case"

                case .waits(let wall, let processor):
                    "takes \(Fleet.Limits.spelled(wall)) and computes for \(Fleet.Limits.spelled(processor)) of it, so it waits: "
                        + "let the test advance a Clock.Test instead of waiting"
                }
            self.init(code: .test, subject: test.name, place: test.place, advice: advice)
        }

        package static func package(_ name: Swift.String, processor: Swift.Duration) -> Self? {
            guard processor > Fleet.Limits.package else { return nil }
            return .init(
                code: .package,
                subject: name,
                place: nil,
                advice: "its tests use \(Fleet.Limits.spelled(processor)) of processor time, over the limit of "
                    + "\(Fleet.Limits.spelled(Fleet.Limits.package)): make the slowest tests smaller"
            )
        }

        package static func runaway(_ target: Swift.String, running: Test::Test.Apple.Stream.Function?, after seconds: Swift.Int) -> Self {
            .init(
                code: .runaway,
                subject: running?.name ?? target,
                place: running?.place,
                advice: "was stopped after \(seconds) s of processor time: find what never ends"
            )
        }
    }

    extension Fleet.Limits.Finding: CustomStringConvertible {
        package var description: Swift.String { "\(code)\t\(subject)\t\(place.map { "\($0)" } ?? "-")\t\(advice)" }
    }
#endif
