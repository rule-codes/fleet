#if Command
    internal import Cardinal
    internal import Fleet

    extension Fleet.Sweep {
        static func rest(of total: Swift.Int, without parts: [Swift.Int]) -> Swift.Int {
            let left = Cardinal(UInt(clamping: total)).subtract.saturating(Cardinal(UInt(clamping: sum(parts))))
            return Swift.Int(clamping: left.underlying)
        }
    }
#endif
