#if Command
    import Fleet
    import Fleet_Policy
    import Fleet_Policy_Test_Support
    import Lint
    import Lint_Place
    import Testing

    @Suite struct `Fleet.Policy Tests` {
        @Test func `the empty policy judges nothing and stands where none is bound`() {
            let empty = Fleet.Policy.current
            #expect(empty.bundles { $0 }.isEmpty)
            #expect(empty.asked.isEmpty && empty.definitions.isEmpty && empty.words.isEmpty && empty.rules.isEmpty)
            #expect(empty.binary == Fleet.Policy.empty.binary)
            #expect(Fleet.Policy.Subject.allCases.allSatisfy { empty.tokens(on: $0).isEmpty })
        }

        @Test func `a subject names the rules a policy gives it`() {
            var policy = Fleet.Policy.empty
            policy.subjects = [.lock: ["legacy lock", "nonstandard lock"]]
            #expect(policy.tokens(on: .lock) == ["legacy lock", "nonstandard lock"])
            #expect(policy.tokens(on: .sleep).isEmpty)
        }

        @Test func `a binary is found at the address of its repository`() {
            let binary = Fleet.Policy.Binary(repository: .init(owner: "stack", name: "box"), product: Fleet.Policy.empty.binary.product)
            #expect(binary.address == "https://github.com/stack/box")
        }

        @Test func `a trait binds its policy for the time of the test`() async throws {
            var policy = Fleet.Policy.empty
            policy.rules = ["Sources/A"]
            let test = try #require(Test.current)
            try await Fleet.Policy.Bound(policy).provideScope(for: test, testCase: nil) {
                #expect(Fleet.Policy.current.rules == ["Sources/A"])
            }
            #expect(Fleet.Policy.current.rules.isEmpty)
        }

        @Test func `a repository takes its place from what is known of it`() {
            let standing = Fleet.Repository.Standing(kind: "standard", namespaces: ["iso-9613"], neighbours: ["iso-1"])
            let place = Lint.Place.Repository(.init(name: "iso-9613-1"), standing: standing)
            #expect(place.name == "iso-9613-1")
            #expect(place.kind == "standard")
            #expect(place.namespaces == ["iso-9613"])
            #expect(place.neighbours == ["iso-1"])
        }

        @Test(arguments: [("swift-Radix", ["radix"]), ("ietf-rfc-3986", ["ietf", "rfc", "3986"]), ("apple-publications", ["apple"])])
        func `the words of a repository leave out the language and the publications`(name: Swift.String, words: [Swift.String]) {
            #expect(Lint.Place.Repository(name, kind: "standard").words == words)
        }
    }
#endif
