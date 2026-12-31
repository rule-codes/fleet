extension Fleet {
    public enum Publisher: Swift.Sendable, Swift.Hashable {
        case body(Swift.String)
        case company(Swift.String)
        case worded(Swift.String)
    }
}

extension Fleet.Publisher {
    public static let known: [Swift.String: Self] = [
        "3d-systems": .company("3D Systems"),
        "amazon": .company("Amazon"),
        "anthropic": .company("Anthropic"),
        "apple": .company("Apple"),
        "arm": .company("Arm"),
        "bipm": .body("the BIPM"),
        "bluesky": .company("Bluesky"),
        "cipa": .body("CIPA"),
        "clever-cloud": .company("Clever Cloud"),
        "cloudflare": .company("Cloudflare"),
        "docker": .company("Docker"),
        "dublincore-org": .body("the Dublin Core Metadata Initiative"),
        "dwarf": .body("the DWARF Debugging Information Format Committee"),
        "ecma": .body("Ecma International"),
        "elastic": .company("Elastic"),
        "eu": .body("the European Union"),
        "fido": .body("the FIDO Alliance"),
        "github": .company("GitHub"),
        "google": .company("Google"),
        "iana": .body("IANA"),
        "iec": .body("the IEC"),
        "ieee": .body("the IEEE"),
        "ietf": .body("the IETF"),
        "incits": .body("INCITS"),
        "intel": .company("Intel"),
        "iso": .body("ISO"),
        "itu": .body("the ITU"),
        "lettermint": .company("Lettermint"),
        "linkedin": .company("LinkedIn"),
        "mailgun": .company("Mailgun"),
        "meta": .company("Meta"),
        "microsoft": .company("Microsoft"),
        "nist": .body("NIST"),
        "nl": .body("the Dutch government"),
        "oasis": .body("OASIS"),
        "oci": .body("the Open Container Initiative"),
        "ollama": .company("Ollama"),
        "openai": .company("OpenAI"),
        "openapi": .body("the OpenAPI Initiative"),
        "openid": .body("the OpenID Foundation"),
        "smpte": .body("SMPTE"),
        "stanford": .body("Stanford University"),
        "stripe": .company("Stripe"),
        "supabase": .company("Supabase"),
        "tiktok": .company("TikTok"),
        "tis": .body("the TIS Committee"),
        "unicode": .worded("not in any way associated with or endorsed or sponsored by Unicode, Inc. (aka The Unicode Consortium)"),
        "upstash": .company("Upstash"),
        "w3c": .body("the W3C"),
        "wavefront": .company("Wavefront Technologies"),
        "whatwg": .body("the WHATWG"),
        "workos": .company("WorkOS"),
        "wp-travel": .company("WP Travel"),
        "x": .company("X Corp."),
        "zilliz": .company("Zilliz"),
    ]

    public static let namespaces: Swift.Set<Swift.String> = [
        "3d-systems", "cipa-dc", "ecma", "iec", "ieee", "ietf-bcp", "ietf-rfc", "incits", "iso", "itu-r", "itu-r-bs", "itu-r-bt", "itu-t",
        "itu-t-e", "itu-t-h", "itu-t-t", "nist-fips", "nist-sp", "nist-sp-800", "smpte-st", "w3c",
    ]

    public static let others: Swift.Set<Swift.String> = ["bottosson", "linux", "llvm"]

    public static let kept: Swift.Set<Swift.String> = ["dwarf", "openapi", "wp-travel"]

    public static let pending: [Swift.String: Swift.String] = ["3d-systems": "https://github.com/rule-codes/Issues/issues/414"]

    public static func isAlone(_ name: Swift.String) -> Swift.Bool {
        let name = name.lowercased()
        return (known[name] != nil || others.contains(name)) && !kept.contains(name) && pending[name] == nil
    }

    public init?(of package: Swift.String) {
        var prefix = package[...]
        while true {
            if let known = Self.known[Swift.String(prefix)] {
                self = known
                return
            }
            guard let dash = prefix.lastIndex(of: "-") else { return nil }
            prefix = prefix[..<dash]
        }
    }

    public static func isNamespace(_ package: Swift.String) -> Swift.Bool {
        namespaces.contains(package) || package.hasSuffix("-publications")
    }
}
