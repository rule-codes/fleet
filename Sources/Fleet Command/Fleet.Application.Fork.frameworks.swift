#if Command
    import JSON
    import Fleet

    extension Fleet.Application.Fork {
        static func frameworks(until end: Swift.ContinuousClock.Instant) async throws(Fleet::Fleet.Error) -> [Swift.String] {
            #if os(macOS)
                let shown = try await Fleet.Application.Sweep.step(["xcrun", "--sdk", "macosx", "--show-sdk-platform-path"], until: end)
                guard shown.code == 0, let platform = shown.out.split(separator: "\n").first else {
                    throw .process("xcrun names no platform folder: \(shown.err.prefix(400))")
                }
                let information = try await Fleet.Application.Sweep.step(["swiftc", "-print-target-info"], until: end)
                let resources = Fleet.Application.Sweep.Start.parsed(information.out).flatMap { Swift.String($0["paths"]["runtimeResourcePath"] as JSON?) }
                let testing = resources.map { ":\($0)/macosx/testing" } ?? ""
                return [
                    "DYLD_FRAMEWORK_PATH=\(platform)/Developer/Library/Frameworks",
                    "DYLD_LIBRARY_PATH=\(platform)/Developer/usr/lib\(testing)",
                ]
            #else
                return []
            #endif
        }
    }
#endif
