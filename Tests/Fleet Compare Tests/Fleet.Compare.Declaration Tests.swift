#if Command
    import Fleet
    import Testing

    @testable import Fleet_Compare

    extension Fleet.Compare.Declaration {
        @Suite struct Test {
            static func function(
                _ name: String = "doubled",
                of parameter: String = "values",
                held: String = "held",
                throwing: String = "",
                prefix: String = "public static ",
                type: String = "Int"
            ) -> String {
                """
                \(prefix)func \(name)(_ \(parameter): [\(type)])\(throwing) -> [\(type)] {
                    var \(held): [\(type)] = []
                    for value in \(parameter) where value > 0 {
                        \(held).append(value)
                        \(held).append(value + value)
                    }
                    return \(held).sorted().reversed().map { $0 }
                }
                """
            }

            static func read(_ source: String) throws -> Fleet.Compare.Declaration {
                try #require(Fleet.Compare.Source(source).declarations.first)
            }

            static func repeats(_ upper: String, _ lower: String) throws -> Bool {
                try read("extension Upper { \(upper) }").repeats(try read("extension Lower { \(lower) }"))
            }

            @Test func `a public function with the same name, signature and body is repeated, whatever the names bound inside`() throws {
                #expect(try Self.repeats(Self.function(prefix: "static "), Self.function()))
                #expect(try Self.repeats(Self.function(of: "numbers", held: "out"), Self.function()))
                #expect(try Self.repeats(Self.function(type: "Swift::Int"), Self.function()))
                #expect(try Self.read(Self.function()).repeats(try Self.read("public extension Lower { \(Self.function(prefix: "static ")) }")))
            }

            @Test func `another name, type, error or body, or a function beneath that cannot be called, is not repeated`() throws {
                #expect(try !Self.repeats(Self.function("tripled"), Self.function()))
                #expect(try !Self.repeats(Self.function(type: "UInt"), Self.function()))
                #expect(try !Self.repeats(Self.function(throwing: " throws(A)"), Self.function(throwing: " throws(B)")))
                #expect(try !Self.repeats(Self.function().replacing("value > 0", with: "value > 1"), Self.function()))
                #expect(try !Self.repeats(Self.function(), Self.function(prefix: "static ")))
                #expect(try !Self.repeats(Self.function(), Self.function(prefix: "private static ")))
            }

            @Test func `instance members of types of different names are only alike`() throws {
                #expect(try !Self.repeats(Self.function(prefix: "public "), Self.function(prefix: "public ")))
                let one = try Self.read("extension A.Node { \(Self.function(prefix: "public ")) }")
                #expect(one.repeats(try Self.read("extension B.Node { \(Self.function(prefix: "public ")) }")))
            }

            @Test func `a short body and a body for another platform are not repeated`() throws {
                #expect(try !Self.repeats("static func one() -> Int { 1 }", "public static func one() -> Int { 1 }"))
                let linux = "#if os(Linux)\n\(Self.function())\n#endif"
                let windows = "#if os(Windows)\n\(Self.function())\n#endif"
                #expect(try !Self.read(linux).repeats(try Self.read(windows)))
                #expect(try Self.read(linux).repeats(try Self.read(Self.function())))
            }

            @Test func `a member its type's protocol asks for is known as one`() throws {
                var requirements = Fleet.Compare.Requirements()
                requirements.read("protocol Parsing: Sendable { func parse() }\nprotocol Strict: Parsing {}\nstruct A: Strict {}\nstruct B: Encodable {}")
                #expect(requirements.require(try Self.read("extension A { func parse() { one() } }")))
                #expect(requirements.require(try Self.read("extension B { func encode(to encoder: any Encoder) { one() } }")))
                #expect(!requirements.require(try Self.read("extension A { func other() { one() } }")))
                #expect(!requirements.require(try Self.read("func parse() { one() }")))
            }
        }
    }
#endif
