#if Command
    package import Byte
    internal import Fleet

    extension Fleet.Coverage {
        package struct Profile: Sendable {
            package let bytes: [Byte]
        }
    }

    extension Fleet.Coverage.Profile {
        package static let limit: Swift.UInt64 = 1 << 56

        private static let magic: Swift.UInt64 = 0xff6c_7072_6f66_7281
        private static let version: Swift.UInt64 = 10
        private static let header = 128
        private static let record = 64

        package init?(capping raw: [Byte]) {
            func word(_ offset: Swift.Int) -> Swift.UInt64 {
                (0..<8).reduce(0) { $0 | Swift.UInt64(raw[offset + $1].bitPattern) << (8 * $1) }
            }
            func size(_ offset: Swift.Int) -> Swift.Int? { Swift.Int(exactly: word(offset)).flatMap { $0 <= raw.count ? $0 : nil } }
            guard raw.count >= Self.header, word(0) == Self.magic, word(8) & 0xffff_ffff == Self.version,
                let identifiers = size(16), let records = size(24), let padding = size(32), let count = size(40)
            else { return nil }
            let start = Self.header + identifiers + records * Self.record + padding
            guard start + count * 8 <= raw.count else { return nil }
            var capped = raw
            for offset in Swift.stride(from: start, to: start + count * 8, by: 8) where word(offset) > Self.limit {
                for byte in 0..<8 { capped[offset + byte] = Byte(bitPattern: Swift.UInt8(truncatingIfNeeded: Self.limit >> (8 * byte))) }
            }
            self.init(bytes: capped)
        }
    }
#endif
