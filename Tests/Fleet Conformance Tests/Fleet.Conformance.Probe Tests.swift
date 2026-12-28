#if Command
    import Path
    import Fleet
    import Fleet_Conformance
    import Testing

    @Suite struct `Fleet.Conformance.Probe Tests` {
        @Test func `the probe is one file that asks every question of the compiler`() throws {
            let subjects = Fleet.Conformance.Reading("public struct A {}\n#if os(Linux)\npublic struct B {}\n#endif", file: "A.swift").resolved
            let (plain, hosted) = (try #require(subjects.first), try #require(subjects.last))
            let questions = [
                Fleet.Conformance.Question(subject: plain, conformance: .sendable, type: "Kit::A"), .init(subject: hosted, conformance: .equatable, type: "Kit::B"),
                .init(subject: hosted, conformance: .hashable, type: "Kit::B.`Protocol`<A.B>"), .init(subject: plain, conformance: .hashable, type: "Kit::Protocol<A>.B"),
            ]
            let probe = Fleet.Conformance.Probe(imports: ["Kit", "Deque"], questions: questions)
            #expect(
                probe.text == """
                    import Deque
                    import Kit

                    func ask<T: Swift.Sendable & ~Swift.Copyable & ~Swift.Escapable>(sendable: T.Type) {}
                    func ask<T: Swift.Equatable & ~Swift.Copyable & ~Swift.Escapable>(equatable: T.Type) {}
                    func ask<T: Swift.Hashable & ~Swift.Copyable & ~Swift.Escapable>(hashable: T.Type) {}

                    final class ProbeObject: Swift.Sendable, Swift.Hashable {
                        static func == (lhs: ProbeObject, rhs: ProbeObject) -> Swift.Bool { lhs === rhs }
                        func hash(into hasher: inout Swift.Hasher) {}
                    }

                    func probe() {
                        ask(sendable: Kit::A.self)
                        #if (os(Linux))
                        ask(equatable: Kit::B.self)
                        #else
                        #warning("absent on this platform")
                        #endif
                        #if (os(Linux))
                        typealias ProbeAsked2 = Kit::B.`Protocol`<A.B>
                        ask(hashable: ProbeAsked2.self)
                        #else
                        #warning("absent on this platform")
                        #endif
                        ask(hashable: Kit::Protocol<A>.B.self)
                    }

                    """
            )
            #expect(probe.lines == [14: questions[0], 16: questions[1], 18: questions[1], 21: questions[2], 22: questions[2], 24: questions[2], 26: questions[3]])
        }
    }
#endif
