#if Command
    import Fleet
    import Fleet_Required
    import Testing

    @Suite struct `Fleet.Required.Suite Tests` {
        @Test func `a function generic over a protocol that gives a verdict is a law suite of that protocol`() {
            let hashing = "static Conformance.Hashing.violation<A where A: Swift.Hashable>(groups: [[A]]) -> Swift.String?"
            #expect(Fleet.Required.Suite(demangled: hashing)?.constraints == ["Swift.Hashable"])
            let answers = "static (extension in Router):HTTP.Law.answers<A where A: Router.HTTP.Operation>(A.Type, (A) -> ()) async -> Swift.Bool"
            #expect(Fleet.Required.Suite(demangled: answers)?.constraints == ["Router.HTTP.Operation"])
            let breaking = "static Conformance.Comparison.violation<A where A: Swift.Comparable>(ascending: [A]) -> Conformance.Conformance.Violation?"
            #expect(Fleet.Required.Suite(demangled: breaking)?.constraints == ["Swift.Comparable"])
        }

        @Test func `equality beside another protocol only compares the answers`() {
            let raw = "static Conformance.Representation.violation<A where A: Swift.Equatable, A: Swift.RawRepresentable>(pairs: [(A, A.RawValue)]) -> Swift.String?"
            #expect(Fleet.Required.Suite(demangled: raw)?.constraints == ["Swift.RawRepresentable"])
        }

        @Test func `a list, a protocol with arguments and a second pair of commas are read`() {
            #expect(Fleet.Required.Suite(demangled: "Kit.law<A, B where A: Kit.P<B, [B]>, B: Kit.Q>(A, B) -> [Kit.Violation]")?.constraints == ["Kit.P<B, [B]>", "Kit.Q"])
            #expect(Fleet.Required.Suite(demangled: "Kit.law<A where A: Swift.Hashable,,B: Kit.Q>(A) -> Swift.Bool")?.constraints == ["Swift.Hashable", "Kit.Q"])
            #expect(Fleet.Required.Suite(demangled: "Kit.law<A, B where A: Kit.P<(B) -> B, B>, B: Kit.Q>(A, B) -> Swift.Bool")?.constraints == ["Kit.P<(B) -> B, B>", "Kit.Q"])
        }

        @Test(arguments: [
            "Kit.law<A where A: ~Swift.Copyable>(A) -> Swift.Bool", "Kit.law<A where A == Swift.Int>(A) -> Swift.Bool", "Kit.law<A where A.B: Kit.P>(A) -> Swift.Bool",
            "Kit.law<A>(A) -> Swift.Bool", "Kit.law<A where A: Kit.P>(A)", "Kit.law<A where A: Kit.P> (A) -> Swift.Bool", "",
            "static Kit.> infix<A where A: Kit.P>(A, A) -> Swift.Bool", "static Kit.< infix<A where A: Kit.P>(A, A) -> Swift.Bool", "Kit.law<A where A: Kit.P>(A)) -> Swift.Bool",
        ])
        func `a function without a protocol its argument conforms to is no law suite`(demangled: Swift.String) {
            #expect(Fleet.Required.Suite(demangled: demangled) == nil)
        }

        @Test func `a function that gives a value, or is not generic itself, is no law suite`() {
            #expect(Fleet.Required.Suite(demangled: "static Kit.Coder.decode<A where A: Swift.Decodable>(A.Type) -> A") == nil)
            #expect(Fleet.Required.Suite(demangled: "static (extension in Laws):Either.Either< where A: Swift.Equatable>.Laws.fold(Either.Either<A, B>) -> Swift.Bool") == nil)
            #expect(Fleet.Required.Suite(demangled: "static Either.Either.Laws.map<A1 where A1: Swift.Equatable>(Either.Either<A, B>, right: (B) -> A1) -> Swift.Bool") == nil)
            #expect(Fleet.Required.Suite(demangled: "Kit.isEven(Swift.Int) -> Swift.Bool") == nil)
        }
    }
#endif
