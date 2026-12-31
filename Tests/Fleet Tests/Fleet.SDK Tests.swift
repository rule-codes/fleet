import Fleet
import Testing

extension Fleet.SDK {
    @Suite struct Test {
        static let sdk = Fleet.SDK(url: "https://example.org/sdk.tar.gz", checksum: "abc123", archive: "/tmp/sdk.tar.gz")

        @Test func `the archive is fetched with retries, measured and installed`() {
            #expect(
                Self.sdk.download == [
                    "curl", "-sSfL", "--retry", "5", "--retry-all-errors", "--create-dirs", "-o", "/tmp/sdk.tar.gz", "https://example.org/sdk.tar.gz",
                ]
            )
            #expect(Self.sdk.measurement == ["package", "compute-checksum", "/tmp/sdk.tar.gz"])
            #expect(Self.sdk.installation == ["sdk", "install", "/tmp/sdk.tar.gz"])
        }

        @Test(arguments: ["abc123", "abc123\n", "Fetching\nabc123\n", "abc123\r\n"])
        func `a measured checksum on a line of its own is accepted`(measured: Swift.String) {
            #expect(Self.sdk.refusal(of: measured) == nil)
        }

        @Test(arguments: ["", "abc12", "abc1234", "checksum: abc123"])
        func `any other measurement is refused, with the address and what was measured`(measured: Swift.String) {
            #expect(Self.sdk.refusal(of: measured) == "https://example.org/sdk.tar.gz does not have the checksum abc123:\n\(measured)")
        }
    }
}
