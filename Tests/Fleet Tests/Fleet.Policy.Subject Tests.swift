#if Command
    import Fleet
    import Fleet_Policy
    import Fleet_Source
    import Git
    import Tagged
    import Testing

    @Suite struct `Fleet.Policy.Subject Tests` {
        @Test func `a fork's file passes the rule another policy names on files, and not the rule of the one before`() {
            let text = "public struct Kept {}\n"
            let upstream = Fleet.Source.Surface.upstream(of: [(path: "Sources/M/kept.swift", text: text)])
            let page = Fleet.Source.Surface.Page(path: "Sources/M/kept.swift", text: text)
            func passes(_ rule: Swift.String) -> Swift.Bool { page.passes(rule: rule, line: 1, column: 1, in: upstream) }
            var other = Fleet.Policy.empty
            other.subjects = [.file: ["house file name"]]
            Fleet.Policy.$current.withValue(other) {
                #expect(passes("house file name"))
                #expect(!passes("bare file name"))
            }
            Fleet.Policy.$current.withValue(.tested) {
                #expect(!passes("house file name"))
                #expect(passes("bare file name"))
            }
        }
    }
#endif
