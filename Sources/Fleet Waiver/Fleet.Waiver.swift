#if Command
    internal import Product_Macro
    package import Path
    package import Fleet
    package import Fleet_Reason

    extension Fleet {
        @Memberwise
        package struct Waiver: Sendable, Hashable {
            package let kind: Kind
            package let file: Path::Path
            package let line: Swift.Int
            package let subject: Swift.String
            package let text: Swift.String
            package let place: Fleet.Reason.Place
        }
    }
#endif
