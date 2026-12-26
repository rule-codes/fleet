#if Command
    import Product_Macro
    package import Rule

    extension Rule.Limits {
        @Memberwise
        package struct Program: Sendable {
            package let name: Swift.String
            package let stream: Stream
        }
    }

    extension Rule.Limits.Program {
        package static func name(ofEvents name: Swift.String) -> Swift.String? {
            name.wholeMatch(of: #/event-stream-[0-9]+-(.+)\.jsonl/#).map { Swift.String($0.1) }
        }
    }
#endif
