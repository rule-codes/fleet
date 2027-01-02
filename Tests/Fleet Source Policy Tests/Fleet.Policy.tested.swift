#if Command
    import Fleet
    import Fleet_Policy
    import Fleet_Policy_Test_Support
    import Fleet_Test_Support
    import Testing

    extension Fleet.Policy {
        static var tested: Fleet.Policy { .acme(identity: .init(), instance: .tested) }
    }

    extension Trait where Self == Fleet.Policy.Bound {
        static var tested: Self { .init(.tested) }
    }
#endif
