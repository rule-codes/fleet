import Rule
import Testing

@Suite struct `Rule.Error Tests` {
    @Test func `an error says its message, and one of no measure says so`() {
        let errors: [Rule.Error] = [.configuration("a"), .filesystem("b"), .process("c"), .repository("d"), .unmeasured("e")]
        #expect(errors.map(\.description) == ["a", "b", "c", "d", "UNMEASURED: e"])
    }
}
