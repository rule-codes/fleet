#if Command
    import Source
    import Source_Swift
    import Fleet
    import Fleet_Counted
    import Testing

    @Suite
    struct `Fleet.Counted.declarations Tests` {
        @Test
        func `an import under a flag that nothing sets is left out, and one that may be set is kept`() {
            let source = """
                #if IN_THE_TOOLCHAIN
                    import Closed
                #elseif Kit_Dates
                    import Dates
                #else
                    import Other
                #endif
                #if !IN_THE_TOOLCHAIN && os(Linux)
                    import Kit_Linux
                #endif
                #if STATED || IN_THE_TOOLCHAIN
                    import Stated
                #endif
                #if SWIFT_PACKAGE
                    import Packaged
                #endif
                """
            let manifest = Fleet.Counted.Manifest(#"let package = Package(name: "Kit", targets: [.target(name: "Kit", swiftSettings: [.define("STATED")])])"#)
            #expect(Source::Source.Swift.guarded(in: source, traits: ["Kit_Dates"], unset: { !manifest.canSet($0) }) == ["Dates", "Kit_Linux", "Stated", "Packaged"])
            #expect(Source::Source.Swift.guarded(in: source, unset: { !manifest.canSet($0) }) == ["Other", "Kit_Linux", "Stated", "Packaged"])
            #expect(Source::Source.Swift.guarded(in: source) == ["Closed", "Dates", "Other", "Kit_Linux", "Stated", "Packaged"])
        }
    }
#endif
