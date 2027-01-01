#if Command
    import Fleet
    import Fleet_Shader
    import IETF_RFC_3986
    import NIST_FIPS_180
    import Testing

    extension Fleet.Shader.SDK {
        @Suite struct Test {
            static let checksum = "abababababababababababababababababababababababababababababababab"

            static func sdk() throws -> Fleet.Shader.SDK {
                .init(
                    url: try IETF.RFC.`3986`.URI("https://example.org/sdk.tar.gz"),
                    checksum: try #require(NIST.FIPS.`180`.Digest(hex: checksum)),
                    archive: "/tmp/sdk.tar.gz"
                )
            }

            @Test func `the archive is fetched with retries, measured and installed`() throws {
                let sdk = try Self.sdk()
                #expect(
                    sdk.download == [
                        "curl", "-sSfL", "--retry", "5", "--retry-all-errors", "--create-dirs", "-o", "/tmp/sdk.tar.gz", "https://example.org/sdk.tar.gz",
                    ]
                )
                #expect(sdk.measurement == ["package", "compute-checksum", "/tmp/sdk.tar.gz"])
                #expect(sdk.installation == ["sdk", "install", "/tmp/sdk.tar.gz"])
            }

            @Test(arguments: [checksum, checksum + "\n", "Fetching\n" + checksum + "\n", checksum + "\r\n"])
            func `a measured checksum on a line of its own is accepted`(measured: Swift.String) throws {
                #expect(try Self.sdk().refusal(of: measured) == nil)
            }

            @Test(arguments: ["", Swift.String(checksum.dropLast()), checksum + "a", "checksum: " + checksum])
            func `any other measurement is refused, with the address and what was measured`(measured: Swift.String) throws {
                #expect(try Self.sdk().refusal(of: measured) == "https://example.org/sdk.tar.gz does not have the checksum \(Self.checksum):\n\(measured)")
            }
        }
    }
#endif
