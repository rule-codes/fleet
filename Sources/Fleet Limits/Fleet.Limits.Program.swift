#if Command
    package import Test
    package import Test_Apple_Stream
    import Product_Macro
    internal import Fleet

    extension Fleet.Limits {
        @Memberwise
        package struct Program: Sendable {
            package let name: Swift.String
            package let stream: Test::Test.Apple.Stream
        }
    }

    extension Fleet.Limits.Program {
        package static func name(ofEvents name: Swift.String) -> Swift.String? {
            guard name.hasPrefix("event-stream-"), name.hasSuffix(".jsonl") else { return nil }
            let parts = name.dropFirst("event-stream-".count).dropLast(".jsonl".count).split(separator: "-", maxSplits: 1)
            guard parts.count == 2, parts[0].allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
            return Swift.String(parts[1])
        }
    }
#endif
