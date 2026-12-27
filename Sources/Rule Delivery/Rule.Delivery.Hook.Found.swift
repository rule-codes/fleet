#if Command && !os(Windows)
    import Cardinal
    import Guidance
    import Rule
    import Rule_Checkout
    import Rule_Checkout_Answer

    extension Rule.Delivery.Hook {
        struct Found {
            var fresh: [Rule.Checkout.Answer.Part] = []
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
