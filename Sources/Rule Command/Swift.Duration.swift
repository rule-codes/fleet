#if Command
    extension Swift.Duration {
        var milliseconds: Swift.Int128 { attoseconds / 1_000_000_000_000_000 }
    }
#endif
