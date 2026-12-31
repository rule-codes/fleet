#if Command
    internal import Source
    internal import Source_Swift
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
        package var signature: Swift.String { Source::Source.Swift.Declaration.signature(of: call) }

        var unqualified: Self { .init(target: target, call: Source::Source.Swift.unqualified(call), labels: Source::Source.Swift.unqualified(labels)) }
    }
#endif
