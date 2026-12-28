#if Command
    import Git
    import Fleet
    import Testing

    @testable import Source_Repair

    extension Fleet.Source.Files {
        @Suite struct Test {
            @Test func `the digest of files follows their paths and contents, never their order`() {
                let a = Fleet.Source.Repair.Staged.File(path: "A.swift", contents: Fixture.bytes("a"))
                let b = Fleet.Source.Repair.Staged.File(path: "B.swift", contents: Fixture.bytes("b"))
                let digest = Fleet.Source.Files.digest([a, b])
                #expect(Fleet.Source.Files.digest([b, a]) == digest)
                #expect(Fleet.Source.Files.digest([.init(path: "A.swift", contents: b.contents), .init(path: "B.swift", contents: a.contents)]) != digest)
                #expect(Fleet.Source.Files.digest([]).hex == "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855")
                #expect(Fleet.Source.Files.digest([a]).hex == "5d200f079ba8f514de8e412604dfeb36b1a130c3a6af2f9e111881ca5d671072")
            }
        }
    }
#endif
