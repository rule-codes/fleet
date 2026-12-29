#if Command
    import Fleet

    extension Fleet.Counted.Baseline {
        package struct Call: Hashable, Sendable {
            package let target: Swift.String
            package let call: Swift.String
            package let labels: Swift.String

            package init(target: Swift.String, call: Swift.String, labels: Swift.String? = nil) {
                self.target = target
                self.call = call
                self.labels = labels ?? call
            }
        }
    }

    extension Fleet.Counted.Baseline.Call {
        package var signature: Swift.String { Fleet.Counted.Declaration.signature(of: call) }

        var unqualified: Self { .init(target: target, call: Fleet.Counted.unqualified(call), labels: Fleet.Counted.unqualified(labels)) }
    }
#endif
