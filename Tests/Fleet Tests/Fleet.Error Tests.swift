import Fleet
import Testing

@Suite struct `Fleet.Error Tests` {
    @Test func `an error says its message, and one of no measure says so`() {
        let errors: [Fleet.Error] = [.configuration("a"), .filesystem("b"), .process("c"), .repository("d"), .unmeasured("e")]
        #expect(errors.map(\.description) == ["a", "b", "c", "d", "UNMEASURED: e"])
    }

    private struct Cause: Swift.Error, CustomStringConvertible { let description = "the cause" }

    @Test func `what cannot be written is a fault of the configuration, under its name`() throws {
        #expect(try Fleet.Error.configuring("a list is not written") { 1 } == 1)
        #expect(throws: Fleet.Error.configuration("a list is not written: the cause")) {
            try Fleet.Error.configuring("a list is not written") { () throws(Cause) in throw Cause() }
        }
    }

    @Test func `what fails under a name says the name and the cause, as the kind that was asked for`() throws {
        #expect(try Fleet.Error.naming("a step") { 1 } == 1)
        #expect(throws: Fleet.Error.filesystem("a step: the cause")) { try Fleet.Error.naming("a step") { () throws(Cause) in throw Cause() } }
        #expect(throws: Fleet.Error.process("a step: the cause")) {
            try Fleet.Error.naming("a step", as: Fleet.Error.process) { () throws(Cause) in throw Cause() }
        }
    }

    @Test func `a step that measures names its failure as unmeasured`() throws {
        #expect(try Fleet.Error.measuring("a step") { 1 } == 1)
        #expect(throws: Fleet.Error.unmeasured("a step: the cause")) { try Fleet.Error.measuring("a step") { () throws(Cause) in throw Cause() } }
    }
}
