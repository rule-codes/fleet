#if Command && !os(Windows)
    import Fleet
    import Fleet_Checkout
    import Fleet_Checkout_Answer

    extension Fleet.Delivery.Store {
        struct Kept {
            let answer: Fleet.Checkout.Answer
            let age: Swift.Duration?
        }
    }
#endif
