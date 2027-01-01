#if Command
    import Source
    import Source_Swift
    import Fleet
    import Fleet_Counted
    import Tagged
    import Testing

    @testable import Fleet_Command

    @Suite
    struct `Fleet.Application.Allocations.Original Tests` {
        typealias Counting = Fleet.Application.Allocations.Counting

        static func counting(_ target: Swift.String) -> Counting {
            let source = "public struct Token { public init() {} }\npublic enum Kit { public static func read(_ token: Token) -> Int { 0 } }"
            return .init(
                library: .init(product: "\(target)", target: "\(target)", path: "Sources/\(target)"),
                declarations: Source::Source.Swift.declarations(in: source),
                types: Source::Source.Swift.types(in: source),
                written: [],
                recorded: []
            )
        }

        static var original: Fleet.Application.Allocations.Original {
            .init(
                commit: "c",
                name: "kit",
                source: .init(package: "kit", traits: [], support: [], checkout: nil),
                countings: [Self.counting("Low"), Self.counting("Kit")]
            )
        }

        @Test
        func `a target the fork does not have shares nothing, and the ones after it still do`() {
            var original = Self.original
            var fork = [Self.counting("Kit")]
            original.share(with: &fork)
            #expect(original.countings[0].types.shared == .init())
            #expect(original.countings[1].types.shared != .init())
            #expect(original.countings[1].types.shared == fork[0].types.shared)
        }

        @Test
        func `what the fork spent is spent in the same target of the original, past one the fork does not have`() {
            var original = Self.original
            var fork = Self.counting("Kit")
            fork.spent = ["Token()"]
            original.spend(with: [fork])
            #expect(original.countings[0].spent.isEmpty)
            #expect(original.countings[1].spent == ["Token()"])
        }
    }
#endif
