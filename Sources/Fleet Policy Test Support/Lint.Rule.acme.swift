#if Command
    public import Lint
    public import Lint_Place

    extension Lint.Rule {
        public static func acme(_ definition: Guidance.Rule<Lint.Place>, flags words: [Swift::String]) -> Lint.Rule {
            Lint.Rule(definition) { source in
                let text = "\(source.tree)"
                return words.contains { text.contains($0) } ? [Lint.Rule.Site(source.tree)] : []
            }
        }

        public static let `temporary name` = acme(.`temporary name`, flags: ["let tmp ", "let _tmp "])

        public static let `local package` = acme(.`local package`, flags: ["path:"])

        public static let `kept output` = acme(.`kept output`, flags: ["print("])

        public static let `sleeping test` = acme(.`sleeping test`, flags: ["sleep("])

        public static let `standard title` = acme(.`standard title`, flags: ["untitled"])

        public static let `comment in source` = acme(.`comment in source`, flags: ["// a "])

        public static func `licence file`(published: Swift::Bool) -> Lint.Rule {
            Lint.Rule(.`licence file`(published: published)) { source in
                "\(source.tree)".contains("licence") ? [] : [Lint.Rule.Site(source.tree)]
            }
        }
    }
#endif
