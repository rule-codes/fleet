#if Command
    internal import Fleet

    extension Fleet.Hook {
        package struct Outcome: Swift.Hashable {
            package let output: Swift.String
            package let error: Swift.String
            package let status: Swift.Int32

            package init(output: Swift.String = "", error: Swift.String = "", status: Swift.Int32 = 0) {
                self.output = output
                self.error = error
                self.status = status
            }
        }
    }
#endif
