#if Command
    internal import Fleet

    extension Fleet.Trap {
        struct Limit: Hashable {
            var low = false
            var high = false
            var step = false
            var tested = false
        }
    }

    extension Fleet.Trap.Limit {
        var untouched: Swift.Bool { !low && !high && !step && !tested }
    }
#endif
