#if Command
    import Fleet
    import Fleet_Policy
    import Fleet_Policy_Test_Support
    import Testing

    extension Fleet.Policy {
        static var tested: Fleet.Policy { .acme(identity: .init()) }
    }

    extension Trait where Self == Fleet.Policy.Bound {
        static var tested: Self { .init(.tested) }
    }
#endif
