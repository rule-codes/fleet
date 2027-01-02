#if Command
    public import Fleet
    import Git

    extension Fleet.Instance {
        public static var acme: Self {
            .init(
                organization: "acme",
                interfaces: "acme-interfaces",
                forks: "acme-forks",
                products: "acme-products",
                author: .init(name: "Ada Tester", address: "ada@acme.example")
            )
        }
    }
#endif
