#if Command
    public import Fleet

    extension Fleet.Repository.Policy.Body {
        public static let read: Swift.String = "2026-12-27"

        public static let all: [Fleet.Repository.Policy.Body] = [unicode, ietf, w3c, whatwg, ecma, nist, adobe]

        static let unicode = Fleet.Repository.Policy.Body(
            name: "Unicode",
            material: "data files of the Unicode Character Database and CLDR, and tables generated from them",
            marker: "Unicode, Inc.",
            notice: .unicode,
            address: "https://github.com/unicode-org/icu/blob/main/LICENSE",
            unread: ["https://www.unicode.org/license.txt"],
            prefix: "unicode-",
            citations: ["Unicode", "CLDR"],
            files: []
        )

        static let ietf = Fleet.Repository.Policy.Body(
            name: "IETF",
            material: "code components (grammar, tables of values, schemas, code) and text of RFCs since 10 November 2008 (RFC 5378)",
            marker: "IETF Trust",
            notice: .ietf,
            address: "https://www.rfc-editor.org/rfc/rfc6234.txt",
            unread: ["https://trustee.ietf.org/license-info"],
            prefix: "ietf-rfc-",
            citations: ["RFC"],
            files: []
        )

        static let w3c = Fleet.Repository.Policy.Body(
            name: "W3C",
            material: "grammar, tables, IDL and text of W3C specifications",
            marker: "W3C",
            notice: nil,
            address: "https://www.w3.org/copyright/software-license-2023/",
            unread: ["https://www.w3.org/copyright/software-license-2023/", "https://www.w3.org/copyright/document-license-2023/"],
            prefix: "w3c-",
            citations: ["W3C"],
            files: []
        )

        static let whatwg = Fleet.Repository.Policy.Body(
            name: "WHATWG",
            material: "portions of WHATWG standards taken into source code",
            marker: "WHATWG",
            notice: .whatwg,
            address: "https://github.com/whatwg/url/blob/main/LICENSE",
            unread: [],
            prefix: "whatwg-",
            citations: ["WHATWG"],
            files: []
        )

        static let ecma = Fleet.Repository.Policy.Body(
            name: "Ecma International",
            material: "test262 test data; grammar, tables and text of Ecma standards (their notice is unread)",
            marker: "Ecma International",
            notice: .ecma,
            address: "https://github.com/tc39/test262/blob/main/LICENSE",
            unread: ["https://ecma-international.org/policies/by-ipr/ecma-text-copyright-policy/"],
            prefix: "ecma-",
            citations: ["Ecma", "ECMA-"],
            files: []
        )

        static let nist = Fleet.Repository.Policy.Body(
            name: "NIST",
            material: "test data and other works of NIST",
            marker: "National Institute of Standards and Technology",
            notice: .nist,
            address: "https://www.nist.gov/open/copyright-fair-use-and-licensing-statements-srd-data-software-and-technical-series-publications",
            unread: [],
            prefix: "nist-",
            citations: ["NIST"],
            files: []
        )

        static let adobe = Fleet.Repository.Policy.Body(
            name: "Adobe",
            material: "metrics of the 14 standard PDF fonts and the Adobe glyph list",
            marker: "Adobe",
            notice: .adobe,
            address: "https://github.com/adobe-type-tools/agl-aglfn/blob/master/LICENSE.md",
            unread: [],
            prefix: nil,
            citations: ["Adobe"],
            files: ["Font.Courier", "Font.Helvetica", "Font.Metrics", "Font.Times", "GlyphName"]
        )
    }
#endif
