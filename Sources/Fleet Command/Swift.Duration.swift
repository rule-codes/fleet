#if Command
    extension Swift.Duration {
        var milliseconds: Swift.Int128 { attoseconds / 1_000_000_000_000_000 }

        var whole: Swift.Int { .init(clamping: attoseconds / 1_000_000_000_000_000_000) }
    }
#endif
