#if Command
    package import IETF_RFC_3986
    package import NIST_FIPS_180
    package import Fleet

    extension Fleet {
        package enum Shader {}
    }

    extension Fleet.Shader {
        package static let release: Swift.String = "6.4.4"

        package static var checksum: NIST.FIPS.`180`.Digest {
            guard let digest = NIST.FIPS.`180`.Digest(hex: "01e9c7af493f398d545050d5279901fff0fd9f3d0bd2fb345fd5ea862063a734") else {
                preconditionFailure("the checksum of the Swift SDK is no digest")
            }
            return digest
        }

        package static var sdk: Swift.String { "swift-\(release)-RELEASE_wasm-embedded" }

        package static var toolchain: Swift.String {
            "https://download.swift.org/swift-\(release)-release/ubuntu2404/swift-\(release)-RELEASE/swift-\(release)-RELEASE-ubuntu24.04.tar.gz"
        }

        package static var download: IETF.RFC.`3986`.URI {
            let address = "https://download.swift.org/swift-\(release)-release/wasm-sdk/swift-\(release)-RELEASE/swift-\(release)-RELEASE_wasm.artifactbundle.tar.gz"
            do throws(IETF.RFC.`3986`.Error) {
                return try IETF.RFC.`3986`.URI(address)
            } catch {
                preconditionFailure("the address of the Swift SDK is no URI: \(error)")
            }
        }
    }
#endif
