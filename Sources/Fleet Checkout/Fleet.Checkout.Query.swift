package import Fleet

extension Fleet.Checkout {
    package enum Query {}
}

extension Fleet.Checkout.Query {
    package static func encoded(_ text: Swift.String) -> Swift.String {
        var result = ""
        for byte in text.utf8 {
            switch byte {
            case 0x30...0x39, 0x41...0x5A, 0x61...0x7A, 0x2D, 0x2E, 0x5F, 0x7E, 0x2F:
                result.unicodeScalars.append(Swift.Unicode.Scalar(byte))

            default:
                result += (byte < 0x10 ? "%0" : "%") + Swift.String(byte, radix: 16, uppercase: true)
            }
        }
        return result
    }

    package static func decoded(_ text: some Swift.StringProtocol) throws(Fleet.Error) -> Swift.String {
        var bytes: [Swift.UInt8] = []
        var iterator = text.utf8.makeIterator()
        while let byte = iterator.next() {
            switch byte {
            case 0x2B:
                bytes.append(0x20)

            case 0x25:
                guard let high = iterator.next().flatMap(Self.digit), let low = iterator.next().flatMap(Self.digit) else {
                    throw .configuration("the query holds a % that two hexadecimal digits do not follow: \(text)")
                }
                bytes.append(high << 4 | low)

            default:
                bytes.append(byte)
            }
        }
        guard let decoded = Swift.String(validating: bytes, as: Swift.UTF8.self) else {
            throw .configuration("the query holds text that is not UTF-8: \(text)")
        }
        return decoded
    }

    private static func digit(_ byte: Swift.UInt8) -> Swift.UInt8? {
        Swift.Character(Swift.Unicode.Scalar(byte)).hexDigitValue.map { Swift.UInt8(truncatingIfNeeded: $0) }
    }
}
