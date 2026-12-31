#if Command
    import Fleet
    import Fleet_Shader
    import IETF_RFC_3986
    import Testing

    @Suite struct `Fleet.Shader Tests` {
        @Test func `the toolchain and its WebAssembly SDK are those of the one release`() {
            let release = Fleet.Shader.release
            let folder = "https://download.swift.org/swift-\(release)-release"
            #expect(Fleet.Shader.toolchain == "\(folder)/ubuntu2404/swift-\(release)-RELEASE/swift-\(release)-RELEASE-ubuntu24.04.tar.gz")
            #expect(Fleet.Shader.download.description == "\(folder)/wasm-sdk/swift-\(release)-RELEASE/swift-\(release)-RELEASE_wasm.artifactbundle.tar.gz")
            #expect(Fleet.Shader.sdk == "swift-\(release)-RELEASE_wasm-embedded")
        }
    }
#endif
