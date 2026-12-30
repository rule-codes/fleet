#if Command
    public import Lint_Place

    extension Guidance.Rule<Lint.Place> {
        public static var `temporary name`: Self {
            Self(
                "temporary name",
                statement: "do not bind a local as `tmp` or `_tmp` — it hides what the value is.",
                reason: "Say what the value is.",
                basis: .judgement("ACME-1"),
                fix: nil,
                applies: .always,
                check: .detector(sees: "every variable bound as `tmp` or `_tmp`; longer names are passed over", repair: .cheap),
                examples: [
                    .breach("binding", at: "Sources/Kit Core/Binding.swift", "let tmp = make()"),
                    .passes("long name", at: "Sources/Kit Core/Value.swift", "let value = make()"),
                ]
            )
        }

        public static var `local package`: Self {
            Self(
                "local package",
                statement: "A dependency is declared by its address.",
                reason: nil,
                basis: .judgement("ACME-2"),
                fix: "Name the address.",
                applies: .path(containing: "Package.swift"),
                check: .detector(sees: "each `path:` in a manifest", repair: .cheap),
                examples: [
                    .breach("by path", at: "Package.swift", "let package = Package(name: \"Kit\", dependencies: [.package(path: \"../kit\")])"),
                    .passes("by address", at: "Package.swift", "let package = Package(name: \"Kit\", dependencies: [.package(url: \"https://acme.example/kit\", branch: \"main\")])"),
                ]
            )
        }

        public static var `kept output`: Self {
            Self(
                "kept output",
                statement: "Source code prints nothing.",
                reason: nil,
                basis: .judgement(nil),
                fix: nil,
                applies: .directory("Sources"),
                check: .detector(sees: "each `print(` under Sources/", repair: .cheap),
                examples: [
                    .breach("prints", at: "Sources/Kit/Kit.swift", "func say() { print(1) }"),
                    .passes("returns", at: "Sources/Kit/Kit.swift", "func say() -> Int { 1 }"),
                    .outside("in a test", at: "Tests/Kit Tests/Kit Tests.swift", "print(1)"),
                ]
            )
        }

        public static var `sleeping test`: Self {
            Self(
                "sleeping test",
                statement: "A test waits for an event, never for a time.",
                reason: nil,
                basis: .judgement(nil),
                fix: nil,
                applies: .tests,
                check: .detector(sees: "each `sleep(` under Tests/", repair: .cheap),
                examples: [
                    .breach("sleeps", at: "Tests/Kit Tests/Kit Tests.swift", "sleep(1)"),
                    .passes("waits", at: "Tests/Kit Tests/Kit Tests.swift", "wait()"),
                ]
            )
        }

        public static var `standard title`: Self {
            let place = Lint.Place.Repository("acme-1", kind: "standard", namespaces: ["acme"])
            return Self(
                "standard title",
                statement: "A standard names its part.",
                reason: nil,
                basis: .judgement(nil),
                fix: nil,
                applies: .holds(Guidance.Fact("a standard", test: Predicate { $0.repository?.kind == "standard" })),
                check: .detector(sees: "each `untitled` in a standard", repair: .cheap),
                examples: [
                    .breach("untitled", at: Lint.Place("Sources/Acme 1/Acme.swift", in: place), "enum untitled {}"),
                    .passes("titled", at: Lint.Place("Sources/Acme 1/Acme.swift", in: place), "enum Acme {}"),
                ]
            )
        }

        public static var `comment in source`: Self {
            Self(
                "comment in source",
                statement: "Code says what it does without a comment.",
                reason: nil,
                basis: .judgement(nil),
                fix: nil,
                applies: .always,
                check: .detector(sees: "each comment that begins with an article", repair: .cheap),
                examples: [
                    .breach("comment", at: "Sources/Kit/Kit.swift", "// a kit\npublic enum Kit {}"),
                    .passes("no comment", at: "Sources/Kit/Kit.swift", "public enum Kit {}"),
                ]
            )
        }

        public static func `licence file`(published: Swift::Bool) -> Self {
            Self(
                "licence file",
                statement: "A manifest names the licence of its package.",
                reason: nil,
                basis: .judgement(nil),
                fix: nil,
                applies: .path(containing: "Package.swift"),
                check: .detector(sees: "a manifest without the word `licence`", repair: .cheap),
                examples: [
                    .breach(published ? "public repository" : "private repository", at: "Package.swift", "let package = 1"),
                    .passes("named", at: "Package.swift", "let licence = 1"),
                ]
            )
        }
    }
#endif
