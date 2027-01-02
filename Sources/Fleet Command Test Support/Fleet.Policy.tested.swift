#if Command
    package import Fleet
    package import Fleet_Policy
    package import Fleet_Policy_Test_Support
    import Fleet_Test_Support
    package import Testing

    extension Fleet.Policy {
        package static var tested: Fleet.Policy { .acme(identity: .built, instance: .tested) }
    }

    extension Trait where Self == Fleet.Policy.Bound {
        package static var tested: Fleet.Policy.Bound { .init(.tested) }
    }
#endif
