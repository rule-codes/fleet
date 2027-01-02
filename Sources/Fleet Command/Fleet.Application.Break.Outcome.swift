#if Command
    internal import Source_Identity
    internal import Source
    import Test
    import Test_Apple_Stream
    import Test_Mutation
    import Fleet
    import Fleet_Limits
    import Fleet_Reason

    extension Fleet.Application.Break {
        struct Outcome {
            var unnoticed: [Test::Test.Mutation] = []
            var untried: [Test::Test.Mutation] = []
            var failure: Fleet::Fleet.Error? = nil
            var reasoned: [(Test::Test.Mutation, Swift.String)] = []
            var answered: [Test::Test.Mutation] = []
            var shared: Swift.Set<Source::Source.Identity> = []
            var judged = Fleet::Fleet.Reason.Judged([], at: [])
            var unsteady: [(Test::Test.Apple.Stream.Function, Fleet.Application.Test.Limits.Configuration)] = []
            var switched: [(Test::Test.Apple.Stream.Function, Fleet.Application.Test.Limits.Configuration)] = []
            var refused: [Test::Test.Mutation] = []
            var beside: [Test::Test.Mutation] = []
            var unmeasured: [Swift.String] = []
            var breaks = 0
            var tried = 0
            var waiting = 0
            var noticed = 0
            var stopped = 0
            var builds = 0
            var building = Spent.zero
            var running = Spent.zero
            var debug = (noticed: 0, builds: 0, building: Spent.zero, running: Spent.zero)
        }
    }
#endif
