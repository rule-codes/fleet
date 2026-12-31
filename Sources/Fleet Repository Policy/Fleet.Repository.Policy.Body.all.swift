#if Command
    public import Fleet

    extension Fleet.Repository.Policy.Body {
        public static let all: [Fleet.Repository.Policy.Body] = [unicode, ietf, w3c, whatwg, ecma, nist, adobe, sil]

        static let unicode = Fleet.Repository.Policy.Body(
            name: "Unicode",
            material: "data files of the Unicode Character Database and CLDR, and tables generated from them",
            marker: "Unicode, Inc.",
            notices: [.init(material: "data files and software", text: .unicode, address: "https://www.unicode.org/license.txt", read: "2026-12-31")],
            prefix: "unicode-",
            citations: ["Unicode", "CLDR"],
            files: []
        )

        static let ietf = Fleet.Repository.Policy.Body(
            name: "IETF",
            material:
                "code components (grammar, tables of values, schemas, code) and text of RFCs since 10 November 2008 (RFC 5378); RFCs of the IAB, the IRTF and independent authors give no BSD licence",
            marker: "IETF Trust",
            notices: [
                .init(
                    material: "code components of RFCs of the IETF stream (section 4.c)",
                    text: .ietf,
                    address: "https://trustee.ietf.org/documents/trust-legal-provisions/tlp-5/",
                    read: "2026-12-31"
                )
            ],
            prefix: "ietf-rfc-",
            citations: ["RFC"],
            files: []
        )

        static let w3c = Fleet.Repository.Policy.Body(
            name: "W3C",
            material: "grammar, tables, IDL and text of W3C specifications",
            marker: "W3C",
            notices: Notice.w3c,
            prefix: "w3c-",
            citations: ["W3C"],
            files: []
        )

        static let whatwg = Fleet.Repository.Policy.Body(
            name: "WHATWG",
            material: "portions of WHATWG standards taken into source code",
            marker: "WHATWG",
            notices: [
                .init(
                    material: "portions of WHATWG standards taken into source code",
                    text: .whatwg,
                    address: "https://github.com/whatwg/url/blob/main/LICENSE",
                    read: "2026-12-27"
                )
            ],
            prefix: "whatwg-",
            citations: ["WHATWG"],
            files: []
        )

        static let ecma = Fleet.Repository.Policy.Body(
            name: "Ecma International",
            material: "test262 test data; grammar, tables and text of Ecma standards",
            marker: "Ecma International",
            notices: Notice.ecma,
            prefix: "ecma-",
            citations: ["Ecma", "ECMA-"],
            files: []
        )

        static let nist = Fleet.Repository.Policy.Body(
            name: "NIST",
            material: "test data and other works of NIST",
            marker: "National Institute of Standards and Technology",
            notices: [
                .init(
                    material: "test data and other works of NIST",
                    text: .nist,
                    address: "https://www.nist.gov/open/copyright-fair-use-and-licensing-statements-srd-data-software-and-technical-series-publications",
                    read: "2026-12-27"
                )
            ],
            prefix: "nist-",
            citations: ["NIST"],
            files: []
        )

        static let adobe = Fleet.Repository.Policy.Body(
            name: "Adobe",
            material: "metrics of the 14 standard PDF fonts and the Adobe glyph list",
            marker: "Adobe",
            notices: [
                .init(
                    material: "metrics of the 14 standard PDF fonts and the Adobe glyph list",
                    text: .adobe,
                    address: "https://github.com/adobe-type-tools/agl-aglfn/blob/master/LICENSE.md",
                    read: "2026-12-27"
                )
            ],
            prefix: nil,
            citations: ["Adobe"],
            files: ["Font.Courier", "Font.Helvetica", "Font.Metrics", "Font.Times", "GlyphName"]
        )

        static let sil = Fleet.Repository.Policy.Body(
            name: "SIL Global",
            material: "the code set of ISO 639-3, whose terms ask for attribution and refuse a means to redistribute it",
            marker: "iso639-3.sil.org",
            notices: Notice.sil,
            prefix: nil,
            citations: ["ISO 639-3"],
            files: []
        )
    }
#endif
