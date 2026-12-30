#if Command
    public import Fleet

    extension Fleet.Repository.Policy {
        public enum Claim {}
    }

    extension Fleet.Repository.Policy.Claim {
        static let claims: Swift.Set<Swift.String> = ["approved", "certified", "official", "validated"]

        static let negations: Swift.Set<Swift.String> = ["never", "no", "nor", "not"]

        static let names: Swift.Set<Swift.String> = [
            "Adobe", "Amazon", "Anthropic", "Apple", "Arm", "AWS", "BIPM", "Bluesky", "CIPA", "Cloudflare", "Docker", "ECMA", "Ecma",
            "FIDO", "GitHub", "Google", "IANA", "IEC", "IEEE", "IETF", "INCITS", "Intel", "ISO", "ITU", "Lettermint", "LinkedIn",
            "Mailgun", "Meta", "Microsoft", "NEN", "NIST", "OASIS", "OpenAI", "SMPTE", "Stripe", "Supabase", "TikTok", "Unicode",
            "Upstash", "W3C", "WHATWG",
        ]

        public static func found(in text: Swift.String) -> [Swift.String] {
            let reach = 3
            return Fleet.Repository.Policy.Prose.paragraphs(of: text).flatMap { paragraph in
                paragraph.split { ".!?;".contains($0) }.compactMap { sentence -> Swift.String? in
                    let words = sentence.split { !($0.isLetter || $0.isNumber) }.map(Swift.String.init)
                    for (place, word) in words.enumerated() where claims.contains(word.lowercased()) {
                        guard !words.prefix(place).contains(where: { negations.contains($0.lowercased()) }) else { continue }
                        let near = words.prefix(place).suffix(reach) + words.dropFirst(place).dropFirst().prefix(reach)
                        if let name = near.first(where: names.contains) { return "\(word) beside \(name)" }
                    }
                    return nil
                }
            }
        }
    }
#endif
