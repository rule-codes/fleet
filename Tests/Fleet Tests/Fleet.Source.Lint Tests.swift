#if Command
    import File_System
    import Git
    import Fleet
    import Fleet_Source
    import Testing

    import struct Swift.String

    @Test(.tested)
    func `the pinned tools are kept once per account, under the cache directory`() throws {
        typealias Lint = Fleet.Source.Application
        let cache = Fixture.temporaryPath("cache")
        let home = Fixture.temporaryPath("home")
        let underCache = try File.Directory(validating: Fixture.join(cache, "rule/source-tools"))
        let underHome = try File.Directory(validating: Fixture.join(home, ".cache/rule/source-tools"))
        #expect(Lint.tools(cache: cache, home: home) == underCache)
        #expect(Lint.tools(cache: nil, home: home) == underHome)
        #expect(Lint.tools(cache: "", home: home + "/") == underHome)
        #expect(Lint.tools(cache: "relative", home: nil) == nil)
        #expect(Lint.tools(cache: nil, home: nil) == nil)
    }
#endif
