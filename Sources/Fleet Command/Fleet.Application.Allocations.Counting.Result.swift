#if Command
    import Product_Macro
    import Fleet
    import Fleet_Counted

    extension Fleet.Application.Allocations.Counting {
        @Memberwise
        struct Result: Hashable {
            let call: Swift.String
            let count: Swift.Int
            let expected: Swift.Int
            let byHand: Swift.Bool
            let key: Swift.String
            let named: Fleet::Fleet.Counted.Baseline.Call
            let values: Swift.String
        }
    }
#endif
