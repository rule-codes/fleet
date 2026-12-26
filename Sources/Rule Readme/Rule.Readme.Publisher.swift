#if Command
    internal import Rule

    extension Rule.Readme {
        enum Publisher: Sendable, Hashable {
            case body(Swift.String)
            case company(Swift.String)
            case worded(Swift.String)
        }
    }

    extension Rule.Readme.Publisher {
        static let known: [Swift.String: Self] = [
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
            "ecma": .body("Ecma International"),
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
            "openid": .body("the OpenID Foundation"),
            "smpte": .body("SMPTE"),
            "stripe": .company("Stripe"),
            "supabase": .company("Supabase"),
            "tiktok": .company("TikTok"),
            "unicode": .worded("not in any way associated with or endorsed or sponsored by Unicode, Inc. (aka The Unicode Consortium)"),
            "upstash": .company("Upstash"),
            "w3c": .body("the W3C"),
            "wavefront": .company("Wavefront Technologies"),
            "whatwg": .body("the WHATWG"),
            "wp-travel": .company("WP Travel"),
            "x": .company("X Corp."),
        ]

        static let series: Swift.Set<Swift.String> = [
            "ietf-bcp", "ietf-rfc", "itu-r", "itu-r-bs", "itu-r-bt", "itu-t", "itu-t-e", "itu-t-h", "itu-t-t", "nist-fips", "nist-sp", "smpte-st",
        ]

        init?(of package: Swift.String) {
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

        static func isNamespace(_ package: Swift.String) -> Swift.Bool {
            known[package] != nil || series.contains(package) || package.hasSuffix("-publications")
        }
    }
#endif
