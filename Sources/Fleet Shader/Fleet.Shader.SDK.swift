#if Command
    package import IETF_RFC_3986
    package import NIST_FIPS_180
    import Fleet
    import Product_Macro

    extension Fleet.Shader {
        @Memberwise
        package struct SDK: Swift.Sendable, Swift.Hashable {
            package let url: IETF.RFC.`3986`.URI
            package let checksum: NIST.FIPS.`180`.Digest
            package let archive: Swift.String
        }
    }

    extension Fleet.Shader.SDK {
        package var download: [Swift.String] {
            ["curl", "-sSfL", "--retry", "5", "--retry-all-errors", "--create-dirs", "-o", archive, url.description]
        }

        package var measurement: [Swift.String] {
            ["package", "compute-checksum", archive]
        }

        package var installation: [Swift.String] {
            ["sdk", "install", archive]
        }

        package func refusal(of measured: Swift.String) -> Swift.String? {
            let expected = checksum.hex
            if measured.split(whereSeparator: { $0.isNewline }).contains(where: { $0 == expected }) { return nil }
            return "\(url) does not have the checksum \(expected):\n\(measured)"
        }
    }
#endif
