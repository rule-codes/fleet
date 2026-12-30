#if Command
    package import Fleet

    extension Fleet {
        package enum Shader {}
    }

    extension Fleet.Shader {
        package static let release: Swift.String = "6.4.4"

        package static let checksum: Swift.String = "01e9c7af493f398d545050d5279901fff0fd9f3d0bd2fb345fd5ea862063a734"

        package static var sdk: Swift.String { "swift-\(release)-RELEASE_wasm-embedded" }

        package static var toolchain: Swift.String {
            "https://download.swift.org/swift-\(release)-release/ubuntu2404/swift-\(release)-RELEASE/swift-\(release)-RELEASE-ubuntu24.04.tar.gz"
        }

        package static var download: Swift.String {
            "https://download.swift.org/swift-\(release)-release/wasm-sdk/swift-\(release)-RELEASE/swift-\(release)-RELEASE_wasm.artifactbundle.tar.gz"
        }
    }
#endif
