#if Command
    internal import Product_Macro
    package import Fleet
    package import Source
    package import Source_Identity

    extension Fleet {
        @Memberwise
        package struct Reason: Hashable {
            package let place: Source::Source.Identity
            package let claim: Claim
            package let text: Swift.String
            package let writer: Job
        }
    }

    extension Fleet.Reason {
        package static let file = "Tests/Fixtures/Reasons.json"

        package func fault(at places: Swift.Set<Source::Source.Identity>) -> Fault? {
            places.contains(place) ? nil : .changed
        }
    }
#endif
