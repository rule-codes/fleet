#if Command
    internal import Cardinal
    internal import Fleet

    extension Fleet.Sweep.Reason {
        struct Excerpt {
            let first: Cardinal
            let last: Cardinal

            init(before: Swift.UInt, line: Swift.Int, after: Swift.UInt) {
                let line = Cardinal(UInt(clamping: line))
                self.first = line.subtract.saturating(Cardinal(before))
                self.last = line.add.saturating(Cardinal(after))
            }
        }
    }
#endif
