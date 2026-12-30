import Fleet
import Testing

@Suite struct `Fleet.Repository.Name Tests` {
    @Test func `a name is lowercase words joined by hyphens`() {
        #expect(["socket", "ietf-rfc-3986", "w3c-webauthn"].allSatisfy(Fleet.Repository.Name.isFormed))
        #expect(!["", "Socket", "a--b", "-a", "a-", "a b", "a_b", "a.b"].contains(where: Fleet.Repository.Name.isFormed))
    }

    @Test func `a name's last word in the plural is found`() {
        #expect(Fleet.Repository.Name.plural("sockets") == "sockets")
        #expect(Fleet.Repository.Name.plural("standard-library-extensions") == nil)
        #expect(["tls", "windows", "acoustics-analysis", "socket"].allSatisfy { Fleet.Repository.Name.plural($0) == nil })
    }

    @Test func `the shortest plural has three letters, and a publisher's namespace is none`() {
        #expect(Fleet.Repository.Name.plural("ads") == "ads")
        #expect(Fleet.Repository.Name.plural("as") == nil)
        #expect(Fleet.Repository.Name.plural("apple-publications") == nil)
    }

    @Test func `the word before publications is a namespace, and before api a vendor`() {
        #expect(Fleet.Repository.Name.namespace("Apple-Publications") == "apple")
        #expect(Fleet.Repository.Name.vendor("stripe-api") == "stripe")
        #expect(Fleet.Repository.Name.vendor("-api") == nil)
        #expect(Fleet.Repository.Name.vendor("api") == nil)
    }

    @Test(
        arguments: [
            ("a:b", "`a:b` has `:`"), ("a ", "`a ` ends in a space"), ("a.", "`a.` ends in a dot"), ("nul.txt", "`nul.txt` is the reserved device name NUL"),
            ("LPT9", "`LPT9` is the reserved device name LPT9"), ("com0", nil), ("a b.swift", nil),
        ] as [(Swift.String, Swift.String?)]
    )
    func `a name Windows cannot hold is refused with the reason`(name: Swift.String, reason: Swift.String?) {
        #expect(Fleet.Repository.Name.refusal(name[...]) == reason)
    }

    @Test func `a service's initials and a publication's own plural name are no plural`() {
        #expect(
            [
                "amazon-sts", "amazon-sqs", "amazon-kms", "amazon-ses", "amazon-cloudwatch-logs", "google-sheets", "amazon-creators",
                "amazon-ads",
            ].allSatisfy {
                Fleet.Repository.Name.plural($0) == nil
            }
        )
        #expect(Fleet.Repository.Name.plural("amazon-sockets") == "sockets")
    }

    @Test func `a name is plural only where the publisher's own usage, kept with it, is plural`() {
        #expect(Fleet.Repository.Name.plural("acme-widgets") == "widgets")
        #expect(
            Fleet.Repository.Name.publications.allSatisfy {
                Fleet.Repository.Name.isFormed($0) && Fleet.Repository.Name.language($0) == nil && Fleet.Repository.Name.plural($0) == nil
            }
        )
        #expect(Fleet.Repository.Name.usage.values.allSatisfy { $0.contains(", https://") })
    }

    @Test func `a programming language in a name is found`() {
        #expect(Fleet.Repository.Name.language("swift-socket") == "swift")
        #expect(Fleet.Repository.Name.language("socket") == nil)
    }
}
