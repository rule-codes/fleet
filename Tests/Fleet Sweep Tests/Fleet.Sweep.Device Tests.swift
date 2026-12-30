#if Command
    import Fleet
    import Testing

    @testable import Fleet_Sweep

    @Suite struct `Fleet.Sweep.Device Tests` {
        @Test func `each device has the destination that Xcode names`() {
            #expect(Fleet.Sweep.Device.allCases.map(\.destination) == ["iOS", "tvOS", "watchOS", "visionOS"])
        }

        @Test func `a list of devices names each once and nothing else`() {
            #expect(Fleet.Sweep.Device.named("ios,tvos") == [.ios, .tvos])
            #expect(Fleet.Sweep.Device.named("ios,ios") == [])
            #expect(Fleet.Sweep.Device.named("ios,linux") == [])
        }

        @Test func `the scheme is the one of the whole package, or the only one`() {
            #expect(Fleet.Sweep.Device.scheme(listed: "no list") == nil)
            #expect(Fleet.Sweep.Device.scheme(listed: #"{"workspace": {"#) == nil)
            #expect(Fleet.Sweep.Device.scheme(listed: "a line\n" + #"{"workspace": {"schemes": ["Kit", "kit-Package"]}}"#) == "kit-Package")
            #expect(Fleet.Sweep.Device.scheme(listed: #"{"project": {"schemes": ["Kit"]}}"#) == "Kit")
            #expect(Fleet.Sweep.Device.scheme(listed: #"{"project": {"schemes": ["Kit", "Other"]}}"#) == nil)
            #expect(Fleet.Sweep.Device.scheme(listed: #"{"project": {}}"#) == nil)
        }
    }
#endif
