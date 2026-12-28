#if Command
    internal import Product_Macro
    package import Fleet

    extension Fleet {
        @Memberwise
        package struct Reason: Hashable {
            package let place: Place
            package let claim: Claim
            package let text: Swift.String
            package let writer: Job
        }
    }

    extension Fleet.Reason {
        package static let file = "Tests/Fixtures/Reasons.json"

        package func fault(at places: Swift.Set<Place>) -> Fault? {
            places.contains(place) ? nil : .changed
        }
    }
#endif
