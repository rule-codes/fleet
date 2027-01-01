import Fleet
import Testing

@Suite
struct `Fleet.Publisher Tests` {
    @Test(arguments: ["3d-systems", "apple", "iso", "Google", "linux", "llvm", "stripe"])
    func `a company's or a body's name alone names no package`(name: Swift.String) {
        #expect(Fleet.Publisher.isAlone(name))
    }

    @Test(arguments: ["apple-publications", "iso-8601", "stripe-api", "dwarf", "openapi", "wp-travel", "yaml", "postgresql"])
    func `a longer name, or a publication's own name, is not a publisher's alone`(name: Swift.String) {
        #expect(!Fleet.Publisher.isAlone(name))
    }
}
