#if Command
    import Lint
    import Lint_Place
    import Lint_Rule_Test_Support
    import Testing

    @testable import Rule_Linter_Rule_Manifest

    extension `Lint.Rule Tests` {
        @Suite
        struct `standard name Tests` {
            @Suite struct Unit {}
            @Suite struct `Edge Case` {}
        }
    }

    extension `Lint.Rule Tests`.`standard name Tests` {
        static func findings(package: Swift::String, target: Swift::String) -> Swift::Int {
            let source = "let package = Package(name: \"\(package)\", targets: [.target(name: \"\(target)\")])"
            return Lint.Rule.`standard name`.observe(Lint.Source.parsed(from: source, file: "Package.swift"), .warning)
                .findings.count
        }
    }

    extension `Lint.Rule Tests`.`standard name Tests`.Unit {
        @Test(arguments: [("akamai-edgegrid", "Akamai Edge Grid"), ("akamai-edgegrid", "Akamai EdgeGrid")])
        func `a compound word written apart is the same word`(package: Swift::String, target: Swift::String) {
            #expect(`Lint.Rule Tests`.`standard name Tests`.findings(package: package, target: target) == 0, "\(target)")
        }
    }

    extension `Lint.Rule Tests`.`standard name Tests`.`Edge Case` {
        @Test(arguments: [
            ("akamai-edgegrid", "Akamai Edge"),
            ("akamai-edgegrid", "Akamai Edge Grid Extra"),
            ("akamai-edge-grid", "Akamai Edgegrid"),
            ("ietf-rfc-3986", "IETF RFC 39 86"),
        ])
        func `other words are another name`(package: Swift::String, target: Swift::String) {
            #expect(`Lint.Rule Tests`.`standard name Tests`.findings(package: package, target: target) == 1, "\(target)")
        }
    }
#endif
