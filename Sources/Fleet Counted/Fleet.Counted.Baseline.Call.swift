#if Command
    import Fleet

    extension Fleet.Counted.Baseline {
        package struct Call: Hashable {
            package let target: Swift.String
            package let call: Swift.String

            package init(target: Swift.String, call: Swift.String) {
                self.target = target
                self.call = call
            }
        }
    }

    extension Fleet.Counted.Baseline.Call {
        var unqualified: Self { .init(target: target, call: Fleet.Counted.unqualified(call)) }
    }
#endif
