#if Command
    extension Fleet.Source.Engine {
        package struct ID: Hashable, Sendable {
            package let token: Swift.String

            package init(_ token: Swift.String) {
                self.token = token
            }
        }
    }

    extension Fleet.Source.Engine.ID: JSON.Coded {

        package static var coder: Coder { Coder() }
    }
#endif
