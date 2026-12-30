#if Command
    internal import Product_Macro
    package import Fleet

    extension Fleet.Readme {
        @Memberwise
        package struct Suite: Sendable, Hashable {
            package let name: Swift.String
            package let marker: Swift.String
            package let isProgram: Swift.Bool
        }
    }

    extension Fleet.Readme.Suite {
        package static let known: [Fleet.Readme.Suite] = [
            .init(name: "Autobahn Testsuite", marker: "autobahn", isProgram: true),
            .init(name: "BoGo", marker: "bogo", isProgram: true),
            .init(name: "h2spec", marker: "h2spec", isProgram: true),
            .init(name: "h3spec", marker: "h3spec", isProgram: true),
            .init(name: "TLS-Anvil", marker: "tls-anvil", isProgram: true),
            .init(name: "tlsfuzzer", marker: "tlsfuzzer", isProgram: true),
            .init(name: "ACVP", marker: "acvp", isProgram: false),
            .init(name: "CAVP", marker: "cavp", isProgram: false),
            .init(name: "hpack-test-case", marker: "hpack-test-case", isProgram: false),
            .init(name: "html5lib-tests", marker: "html5lib-tests", isProgram: false),
            .init(name: "JSONTestSuite", marker: "jsontestsuite", isProgram: false),
            .init(name: "PKITS", marker: "pkits", isProgram: false),
            .init(name: "structured-field-tests", marker: "structured-field-tests", isProgram: false),
            .init(name: "test262", marker: "test262", isProgram: false),
            .init(name: "toml-test", marker: "toml-test", isProgram: false),
            .init(name: "uritemplate-test", marker: "uritemplate-test", isProgram: false),
            .init(name: "web-platform-tests", marker: "web-platform-tests", isProgram: false),
            .init(name: "Wycheproof", marker: "wycheproof", isProgram: false),
            .init(name: "x509-limbo", marker: "x509-limbo", isProgram: false),
            .init(name: "yaml-test-suite", marker: "yaml-test-suite", isProgram: false),
        ]

        package static func found(in texts: [Swift.String]) -> [Fleet.Readme.Suite] {
            var words: Swift.Set<Swift.String> = []
            for text in texts {
                words.formUnion(text.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "-" }.map(Swift.String.init))
            }
            return known.filter { words.contains($0.marker) }
        }
    }
#endif
