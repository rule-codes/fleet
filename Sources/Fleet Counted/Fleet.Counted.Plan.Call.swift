#if Command
    internal import Fleet

    extension Fleet.Counted.Plan {
        package struct Call: Sendable, Hashable {
            package let test: Swift.String
            package let expression: Swift.String
            package let expected: Swift.Int
            package let uses: [Swift.String]
            package let declaration: Swift.String
            package let setup: [Swift.String]
            package let forwarded: Swift.String?

            init(
                test: Swift.String,
                expression: Swift.String,
                expected: Swift.Int,
                uses: [Swift.String],
                declaration: Swift.String,
                setup: [Swift.String] = [],
                forwarded: Swift.String? = nil
            ) {
                self.test = test
                self.expression = expression
                self.expected = expected
                self.uses = uses
                self.declaration = declaration
                self.setup = setup
                self.forwarded = forwarded
            }
        }
    }

    extension Fleet.Counted.Plan.Call {
        var written: [Swift.String] { setup + [expression] + (forwarded.map { [$0] } ?? []) }
    }
#endif
