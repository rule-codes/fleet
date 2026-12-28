import Fleet
import Testing

@Suite struct `Fleet.Error Tests` {
    @Test func `an error says its message, and one of no measure says so`() {
        let errors: [Fleet.Error] = [.configuration("a"), .filesystem("b"), .process("c"), .repository("d"), .unmeasured("e")]
        #expect(errors.map(\.description) == ["a", "b", "c", "d", "UNMEASURED: e"])
    }
}
