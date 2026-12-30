#if Command
    internal import Cardinal
    internal import Fleet

    extension Fleet.Sweep {
        static func sum(_ counts: some Swift.Sequence<Swift.Int>) -> Swift.Int {
            let total = counts.reduce(Cardinal.zero) { $0.add.saturating(Cardinal(UInt(clamping: $1))) }
            return Swift.Int(clamping: total.underlying)
        }
    }
#endif
