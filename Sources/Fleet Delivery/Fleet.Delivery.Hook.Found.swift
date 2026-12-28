#if Command && !os(Windows)
    import Cardinal
    import Guidance
    import Fleet
    import Fleet_Checkout
    import Fleet_Checkout_Answer

    extension Fleet.Delivery.Hook {
        struct Found {
            var fresh: [Fleet.Checkout.Answer.Part] = []
            var named: [Guidance.Fitting] = []
            var past: [Cardinal] = []
            var age: Swift.Duration?
            var missed: [Swift.String] = []
            var isLate = false
            var short: [Swift.String] = []
            var unjudged: Swift.String?
        }
    }
#endif
