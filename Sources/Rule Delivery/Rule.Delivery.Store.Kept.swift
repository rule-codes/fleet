#if Command && !os(Windows)
    import Rule
    import Rule_Checkout
    import Rule_Checkout_Answer

    extension Rule.Delivery.Store {
        struct Kept {
            let answer: Rule.Checkout.Answer
            let age: Swift.Duration?
        }
    }
#endif
