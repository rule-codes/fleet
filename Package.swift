// swift-tools-version: 6.4

import PackageDescription

let vendoredSourceSettings: [SwiftSetting] = [
    .enableExperimentalFeature("Lifetimes"),
    .enableUpcomingFeature("InferIsolatedConformances"),
]

let package = Package(
    name: "fleet",
    platforms: [
        .macOS(.v27),
        .iOS(.v27),
        .tvOS(.v27),
        .watchOS(.v27),
        .visionOS(.v27),
    ],
    products: [
        .executable(
            name: "rule",
            targets: ["Fleet CLI"]
        ),
        .library(
            name: "Linter Rule Rules",
            targets: ["Linter Rule Rules"]
        ),
        .library(
            name: "Linter Product Rules",
            targets: ["Linter Product Rules"]
        ),
        .library(
            name: "Rule Linter Rule Architecture",
            targets: ["Rule Linter Rule Architecture"]
        ),
        .library(
            name: "Rule Linter Rule Naming",
            targets: ["Rule Linter Rule Naming"]
        ),
        .library(
            name: "Rule Linter Rule Manifest",
            targets: ["Rule Linter Rule Manifest"]
        ),
        .library(
            name: "Rule Definitions",
            targets: ["Rule Definitions"]
        ),
        .library(
            name: "Rule Linter Rule SQL",
            targets: ["Rule Linter Rule SQL"]
        ),
        .library(
            name: "Fleet",
            targets: ["Fleet"]
        ),
        .library(
            name: "Fleet Checkout",
            targets: ["Fleet Checkout"]
        ),
        .library(
            name: "Fleet Checkout Answer",
            targets: ["Fleet Checkout Answer"]
        ),
        .library(
            name: "Fleet Command",
            targets: ["Fleet Command"]
        ),
        .library(
            name: "Fleet Policy",
            targets: ["Fleet Policy"]
        ),
        .library(
            name: "Fleet Policy Test Support",
            targets: ["Fleet Policy Test Support"]
        ),
        .plugin(
            name: "Fleet Commit",
            targets: ["Fleet Commit"]
        ),
        .library(
            name: "Fleet Manifest",
            targets: ["Fleet Manifest"]
        ),
        .library(
            name: "Fleet Shell",
            targets: ["Fleet Shell"]
        ),
        .library(
            name: "Fleet Shell Test Support",
            targets: ["Fleet Shell Test Support"]
        ),
        .library(
            name: "Fleet Repository Policy",
            targets: ["Fleet Repository Policy"]
        ),
    ],
    traits: [
        .trait(
            name: "Command",
            description: "The rule command, the linter's rules and all else beside the products Fleet, Fleet Checkout and Fleet Manifest.",
            enabledTraits: ["Manifest"]
        ),
        .trait(
            name: "Manifest",
            description: "Fleet Manifest: the reader of what a package's manifest says about a checkout."
        ),
    ],
    dependencies: [
        .package(url: "https://github.com/rule-codes/ascii", branch: "main"),
        .package(url: "https://github.com/rule-codes/byte", branch: "main"),
        .package(url: "https://github.com/rule-codes/cardinal", branch: "main"),
        .package(url: "https://github.com/rule-codes/text", branch: "main", traits: ["Byte"]),
        .package(url: "https://github.com/rule-codes/tagged", branch: "main"),
        .package(url: "https://github.com/rule-codes/shader-compiler", branch: "main"),
        .package(url: "https://github.com/rule-codes/compiler", branch: "main"),
        .package(url: "https://github.com/rule-codes/compiler-symbol-graph", branch: "main"),
        .package(url: "https://github.com/swiftlang/swift-syntax.git", "604.0.0"..<"605.0.0"),
        .package(
            url: "https://github.com/rule-codes/standard-library-extensions",
            branch: "main"
        ),
        .package(url: "https://github.com/rule-codes/async", branch: "main"),
        .package(url: "https://github.com/rule-codes/either", branch: "main"),
        .package(url: "https://github.com/rule-codes/diagnostic", branch: "main"),
        .package(url: "https://github.com/rule-codes/lint", branch: "main", traits: ["Rule", "Runner"]),
        .package(url: "https://github.com/rule-codes/source", branch: "main"),
        .package(url: "https://github.com/rule-codes/iso-8601-1", branch: "main"),
        .package(url: "https://github.com/rule-codes/iso-4217", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-4648", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-9923", branch: "main"),
        .package(url: "https://github.com/rule-codes/iso-9945", branch: "main", traits: ["ShellCommandLanguage"]),
        .package(url: "https://github.com/rule-codes/nist-fips-180", branch: "main"),
        .package(url: "https://github.com/rule-codes/dwarf", branch: "main"),
        .package(url: "https://github.com/rule-codes/ecma-48", branch: "main"),
        .package(url: "https://github.com/rule-codes/object-code", branch: "main"),
        .package(url: "https://github.com/rule-codes/w3c-webassembly", branch: "main"),
        .package(url: "https://github.com/rule-codes/command", branch: "main"),
        .package(url: "https://github.com/rule-codes/console", branch: "main"),
        .package(url: "https://github.com/rule-codes/environment", branch: "main"),
        .package(url: "https://github.com/rule-codes/file-system", branch: "main", traits: ["Threads"]),
        .package(url: "https://github.com/rule-codes/git", branch: "main", traits: ["JSON"]),
        .package(url: "https://github.com/rule-codes/json", branch: "main", traits: ["Macros", "Version"]),
        .package(url: "https://github.com/rule-codes/kernel", branch: "main"),
        .package(url: "https://github.com/rule-codes/package-manager", branch: "main"),
        .package(url: "https://github.com/rule-codes/package", branch: "main"),
        .package(url: "https://github.com/rule-codes/graph", branch: "main", traits: ["Algorithms"]),
        .package(url: "https://github.com/rule-codes/package-graph", branch: "main", traits: ["SwiftSyntax"]),
        .package(url: "https://github.com/rule-codes/path", branch: "main"),
        .package(url: "https://github.com/rule-codes/time", branch: "main"),
        .package(url: "https://github.com/rule-codes/process", branch: "main"),
        .package(url: "https://github.com/rule-codes/product", branch: "main", traits: ["Macro"]),
        .package(url: "https://github.com/rule-codes/sweep", branch: "main"),
        .package(url: "https://github.com/rule-codes/thread", branch: "main"),
        .package(url: "https://github.com/rule-codes/version", branch: "main", traits: ["Parser"]),
        .package(url: "https://github.com/rule-codes/guidance", branch: "main"),
        .package(url: "https://github.com/rule-codes/markdown", branch: "main"),
    ],
    targets: [
        .target(
            name: "Source Measurement",
            dependencies: [
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .product(name: "JSON Version", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Git JSON", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "Source", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Diagnostic", package: "diagnostic", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "JSON Macros", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ],
            swiftSettings: vendoredSourceSettings
        ),
        .target(
            name: "Source Profile",
            dependencies: [
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .product(name: "JSON Version", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .target(name: "Source Measurement"),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "JSON Macros", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ],
            swiftSettings: vendoredSourceSettings
        ),
        .target(
            name: "Source Swift Format",
            dependencies: [
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Source Measurement"),
                .target(name: "Source Profile"),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            ],
            swiftSettings: vendoredSourceSettings
        ),
        .target(
            name: "Source SwiftLint",
            dependencies: [
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Source Measurement"),
                .target(name: "Source Profile"),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
            ],
            swiftSettings: vendoredSourceSettings
        ),
        .target(
            name: "Source Linter",
            dependencies: [
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Source Measurement"),
                .target(name: "Source Profile"),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Engine", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            ],
            swiftSettings: vendoredSourceSettings
        ),
        .target(
            name: "Source Execution",
            dependencies: [
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Source Measurement"),
                .target(name: "Source Profile"),
                .target(name: "Source Swift Format"),
                .target(name: "Source SwiftLint"),
                .target(name: "Source Linter"),
            ],
            swiftSettings: vendoredSourceSettings
        ),
        .target(
            name: "Source Report",
            dependencies: [
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Git JSON", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Source Measurement"),
                .target(name: "Source Profile"),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "JSON Macros", package: "json", condition: .when(traits: ["Command"])),
            ],
            swiftSettings: vendoredSourceSettings
        ),
        .target(
            name: "Source Repair",
            dependencies: [
                .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Source Measurement"),
                .target(name: "Source Profile"),
                .target(name: "Source Report"),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ],
            swiftSettings: vendoredSourceSettings
        ),
        .target(
            name: "Fleet",
            dependencies: [
                .product(name: "Product Macro", package: "product"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "JSON", package: "json"),
            ]
        ),
        .target(
            name: "Fleet Fanout",
            dependencies: [
                .product(name: "Async Fanout", package: "async"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "Kernel System", package: "kernel"),
            ]
        ),
        .target(
            name: "Fleet Checkout",
            dependencies: [
                .product(name: "Git", package: "git"),
                .target(name: "Fleet"),
            ]
        ),
        .target(
            name: "Fleet Manifest",
            dependencies: [
                .product(name: "File System", package: "file-system"),
                .product(name: "Git", package: "git"),
                .product(name: "Path", package: "path"),
                .target(name: "Fleet"),
                .target(name: "Fleet Checkout"),
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Rule Package", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Manifest Tests",
            dependencies: [
                .product(name: "File System", package: "file-system"),
                .product(name: "Git", package: "git"),
                .target(name: "Fleet"),
                .target(name: "Fleet Checkout"),
                .target(name: "Fleet Manifest"),
                .product(name: "Path", package: "path"),
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax"),
                .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
            ],
            exclude: ["Fixtures"]
        ),
        .target(
            name: "Fleet Checkout Answer",
            dependencies: [
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .product(name: "Guidance", package: "guidance", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Fleet Checkout"),
            ]
        ),
        .testTarget(
            name: "Fleet Checkout Answer Tests",
            dependencies: [
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .product(name: "Guidance", package: "guidance", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Fleet Checkout"),
                .target(name: "Fleet Checkout Answer"),
            ]
        ),
        .target(
            name: "Fleet Shell",
            dependencies: [
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Git Command", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "ISO 9945 Utility Write", package: "iso-9945", condition: .when(platforms: [.macOS, .iOS, .tvOS, .watchOS, .visionOS, .linux], traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
            ]
        ),
        .target(
            name: "Fleet Shell Test Support",
            dependencies: [
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Fleet Shell"),
            ],
            path: "Tests/Support"
        ),
        .testTarget(
            name: "Fleet Shell Tests",
            dependencies: [
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Fleet Shell"),
                .target(name: "Fleet Shell Test Support"),
            ]
        ),
        .testTarget(
            name: "Fleet Checkout Tests",
            dependencies: [
                .product(name: "Git", package: "git"),
                .target(name: "Fleet"),
                .target(name: "Fleet Checkout"),
            ]
        ),
        .target(
            name: "Fleet Source Workspace",
            dependencies: [
                .target(name: "Fleet"),
                .target(name: "Fleet Manifest"),
                .target(name: "Fleet Source Policy"),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Git Client", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Source Measurement"),
                .product(name: "Package Manager Model", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Source Policy",
            dependencies: [
                .target(name: "Fleet Policy"),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .target(name: "Source Profile"),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Compare",
            dependencies: [
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Compare Tests",
            dependencies: [
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Compare"),
                .target(name: "Fleet"),
            ]
        ),
        .target(
            name: "Fleet CI Canon",
            dependencies: [
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "ASCII", package: "ascii", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet CI Validation",
            dependencies: [
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Git Client", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .product(name: "Environment", package: "environment", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Repository Policy",
            dependencies: [
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager Model", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Source Profile",
            dependencies: [
                .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Fleet Policy"),
                .target(name: "Fleet Source Policy"),
                .target(name: "Source Measurement"),
                .target(name: "Source Profile"),
            ]
        ),
        .target(
            name: "Fleet Source",
            dependencies: [
                .target(name: "Fleet Policy"),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .product(name: "JSON Version", package: "json", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Counted"),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Environment", package: "environment", condition: .when(traits: ["Command"])),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Fleet Source Policy"),
                .target(name: "Fleet Source Profile"),
                .target(name: "Fleet Source Workspace"),
                .product(name: "Async Fanout", package: "async", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .target(name: "Source Execution"),
                .target(name: "Source Measurement"),
                .target(name: "Source Profile"),
                .target(name: "Source Repair"),
                .target(name: "Source Linter"),
                .target(name: "Source Report"),
                .target(name: "Source Swift Format"),
                .target(name: "Source SwiftLint"),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Source Workspace Tests",
            dependencies: [
                .target(name: "Fleet"),
                .target(name: "Fleet Source Workspace"),
                .target(name: "Source Measurement"),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Git Client", package: "git", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Source Profile Tests",
            dependencies: [
                .target(name: "Fleet"),
                .target(name: "Fleet Policy"),
                .target(name: "Fleet Policy Test Support"),
                .target(name: "Rule Policy"),
                .target(name: "Fleet Source Policy"),
                .target(name: "Fleet Source Profile"),
                .target(name: "Source Measurement"),
                .target(name: "Source Profile"),
                .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Tagged", package: "tagged", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Tests",
            dependencies: [
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Tagged", package: "tagged", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Fleet Policy"),
                .target(name: "Fleet Policy Test Support"),
                .target(name: "Fleet Source"),
                .target(name: "Rule Policy"),
                .target(name: "Source Measurement"),
                .target(name: "Source Report"),
                .target(name: "Source Swift Format"),
                .target(name: "Source SwiftLint"),
            ],
            path: "Tests/Fleet Tests"
        ),
        .testTarget(
            name: "Fleet Source Tests",
            dependencies: [
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Git Client", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions", condition: .when(traits: ["Command"])),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Fleet Policy"),
                .target(name: "Fleet Policy Test Support"),
                .target(name: "Fleet Source"),
                .target(name: "Fleet Source Policy"),
                .target(name: "Fleet Source Profile"),
                .target(name: "Fleet Source Workspace"),
                .target(name: "Rule Policy"),
                .target(name: "Source Execution"),
                .target(name: "Source Linter"),
                .target(name: "Source Measurement"),
                .target(name: "Source Profile"),
                .target(name: "Source Repair"),
                .target(name: "Source Report"),
            ]
        ),
        .testTarget(
            name: "Source Measurement Tests",
            dependencies: [
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Source Measurement"),
            ]
        ),
        .testTarget(
            name: "Source Profile Tests",
            dependencies: [
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Source Measurement"),
                .target(name: "Source Profile"),
            ]
        ),
        .testTarget(
            name: "Source SwiftLint Tests",
            dependencies: [
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Source Measurement"),
                .target(name: "Source Profile"),
                .target(name: "Source SwiftLint"),
            ]
        ),
        .testTarget(
            name: "Source Report Tests",
            dependencies: [
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .target(name: "Source Measurement"),
                .target(name: "Source Profile"),
                .target(name: "Source Report"),
            ]
        ),
        .testTarget(
            name: "Source Repair Tests",
            dependencies: [
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Source Measurement"),
                .target(name: "Source Profile"),
                .target(name: "Source Repair"),
            ]
        ),
        .testTarget(
            name: "Source Linter Tests",
            dependencies: [
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Source Linter"),
                .target(name: "Source Measurement"),
                .target(name: "Source Profile"),
            ]
        ),
        .testTarget(
            name: "Source Execution Tests",
            dependencies: [
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Source Execution"),
                .target(name: "Source Measurement"),
                .target(name: "Source Profile"),
            ]
        ),
        .testTarget(
            name: "Fleet CI Canon Tests",
            dependencies: [
                .product(name: "Tagged", package: "tagged", condition: .when(traits: ["Command"])), .target(name: "Fleet"), .target(name: "Fleet CI Canon"), .target(name: "Fleet Repository Policy"),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Repository Policy Tests",
            dependencies: [
                .product(name: "Tagged", package: "tagged", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Repository Policy"),
                .target(name: "Fleet"),
                .product(name: "Package Manager", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager Model", package: "package-manager", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Source Swift Format Tests",
            dependencies: [
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Source Measurement"),
                .target(name: "Source Profile"),
                .target(name: "Source Swift Format"),
            ]
        ),
        .testTarget(
            name: "Fleet Source Policy Tests",
            dependencies: [
                .target(name: "Fleet Policy"),
                .target(name: "Fleet Policy Test Support"),
                .target(name: "Rule Policy"),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Source Policy"),
                .target(name: "Fleet"),
                .target(name: "Source Profile"),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet CI Validation Tests",
            dependencies: [
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet CI Validation"),
                .target(name: "Fleet"),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Shader",
            dependencies: [
                .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Git Client", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Shader Compiler", package: "shader-compiler", condition: .when(traits: ["Command"])),
                .product(name: "W3C WebAssembly", package: "w3c-webassembly", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Shader Tests",
            dependencies: [
                .target(name: "Fleet"),
                .target(name: "Fleet Shader"),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Git Client", package: "git", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Composition",
            dependencies: [
                .product(name: "ECMA 48", package: "ecma-48", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Git JSON", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "JSON Macros", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager Model", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Composition Tests",
            dependencies: [
                .target(name: "Fleet Fanout"),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Async Fanout", package: "async", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Composition"),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager Model", package: "package-manager", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Sweep",
            dependencies: [
                .target(name: "Fleet Policy"),
                .product(name: "IETF RFC 9923", package: "ietf-rfc-9923", condition: .when(traits: ["Command"])),
                .product(name: "Tagged", package: "tagged", condition: .when(traits: ["Command"])),
                .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Composition"),
                .target(name: "Fleet"),
                .target(name: "Fleet Counted"),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .product(name: "Standard Library Extensions", package: "standard-library-extensions", condition: .when(traits: ["Command"])),
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .product(name: "Sweep", package: "sweep", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Sweep Tests",
            dependencies: [
                .target(name: "Fleet Policy"),
                .target(name: "Fleet Policy Test Support"),
                .target(name: "Rule Policy"),
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Composition"),
                .target(name: "Fleet"),
                .target(name: "Fleet Sweep"),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Time", package: "time", condition: .when(traits: ["Command"])),
                .product(name: "Sweep", package: "sweep", condition: .when(traits: ["Command"])),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Counted",
            dependencies: [
                .product(name: "ECMA 48", package: "ecma-48", condition: .when(traits: ["Command"])),
                .product(name: "Tagged", package: "tagged", condition: .when(traits: ["Command"])),
                .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
                .product(name: "Standard Library Extensions", package: "standard-library-extensions", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Counted Tests",
            dependencies: [
                .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Counted"),
                .target(name: "Fleet"),
            ]
        ),
        .target(
            name: "Fleet Conformance",
            dependencies: [
                .product(name: "ECMA 48", package: "ecma-48", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Fleet Counted"),
                .target(name: "Fleet Reason"),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Conformance Tests",
            dependencies: [
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Conformance"),
                .target(name: "Fleet Reason"),
                .target(name: "Fleet"),
            ]
        ),
        .target(
            name: "Fleet Reason",
            dependencies: [
                .target(name: "Fleet"),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Reason Tests",
            dependencies: [
                .target(name: "Fleet Reason"),
                .target(name: "Fleet"),
            ]
        ),
        .target(
            name: "Fleet Waiver",
            dependencies: [
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Fleet Reason"),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Waiver Tests",
            dependencies: [
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Waiver"),
                .target(name: "Fleet"),
                .target(name: "Fleet Reason"),
            ]
        ),
        .target(
            name: "Fleet Coverage",
            dependencies: [
                .product(name: "ECMA 48", package: "ecma-48", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Coverage Tests",
            dependencies: [
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Coverage"),
                .target(name: "Fleet"),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Trap",
            dependencies: [
                .product(name: "Graph", package: "graph", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
                .product(name: "Source", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Diagnostic", package: "diagnostic", condition: .when(traits: ["Command"])),
                .product(name: "Text", package: "text", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Fleet Reason"),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Trap Tests",
            dependencies: [
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Trap"),
                .target(name: "Fleet"),
                .target(name: "Fleet Reason"),
            ]
        ),
        .target(
            name: "Fleet Break",
            dependencies: [
                .product(name: "ECMA 48", package: "ecma-48", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Fleet Coverage"),
                .target(name: "Fleet Reason"),
                .product(name: "SwiftOperators", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Break Tests",
            dependencies: [
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Break"),
                .target(name: "Fleet Coverage"),
                .target(name: "Fleet Reason"),
                .target(name: "Fleet"),
            ]
        ),
        .target(
            name: "Fleet Laws",
            dependencies: [
                .target(name: "Fleet"),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Counted"),
                .target(name: "Fleet Coverage"),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Laws Tests",
            dependencies: [
                .target(name: "Fleet Laws"),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Fleet Coverage"),
            ]
        ),
        .target(
            name: "Fleet Standard",
            dependencies: [
                .target(name: "Fleet"),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Standard Tests",
            dependencies: [
                .target(name: "Fleet Standard"),
                .target(name: "Fleet"),
            ]
        ),
        .target(
            name: "Fleet Readme",
            dependencies: [
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .product(name: "ISO 4217", package: "iso-4217", condition: .when(traits: ["Command"])),
                .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
                .product(name: "Markdown", package: "markdown", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Fleet Fork"),
                .target(name: "Fleet Laws"),
                .target(name: "Fleet Standard"),
                .product(name: "Sweep", package: "sweep", condition: .when(traits: ["Command"])),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Readme Tests",
            dependencies: [
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Laws"),
                .product(name: "ISO 4217", package: "iso-4217", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Readme"),
                .target(name: "Fleet Standard"),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
            ]
        ),
        .target(
            name: "Fleet Index",
            dependencies: [
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Index Tests",
            dependencies: [
                .target(name: "Fleet Index"),
                .target(name: "Fleet"),
            ]
        ),
        .target(
            name: "Fleet Required",
            dependencies: [
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Fleet Index"),
                .product(name: "Compiler", package: "compiler", condition: .when(traits: ["Command"])),
                .product(name: "Compiler Symbol Graph", package: "compiler-symbol-graph", condition: .when(traits: ["Command"])),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "Text", package: "text", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Limits",
            dependencies: [
                .target(name: "Fleet"),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Limits Tests",
            dependencies: [
                .target(name: "Fleet Limits"),
                .target(name: "Fleet"),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Required Tests",
            dependencies: [
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Required"),
                .target(name: "Fleet"),
                .target(name: "Fleet Index"),
                .product(name: "Compiler", package: "compiler", condition: .when(traits: ["Command"])),
                .product(name: "Compiler Symbol Graph", package: "compiler-symbol-graph", condition: .when(traits: ["Command"])),
                .product(name: "Text", package: "text", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Usage",
            dependencies: [
                .target(name: "Fleet"),
                .product(name: "Compiler", package: "compiler", condition: .when(traits: ["Command"])),
                .product(name: "Compiler Symbol Graph", package: "compiler-symbol-graph", condition: .when(traits: ["Command"])),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Usage Tests",
            dependencies: [
                .target(name: "Fleet Usage"),
                .target(name: "Fleet"),
                .product(name: "Compiler", package: "compiler", condition: .when(traits: ["Command"])),
                .product(name: "Compiler Symbol Graph", package: "compiler-symbol-graph", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Rename",
            dependencies: [
                .product(name: "ECMA 48", package: "ecma-48", condition: .when(traits: ["Command"])),
                .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "Tagged", package: "tagged", condition: .when(traits: ["Command"])),
                .product(name: "Text", package: "text", condition: .when(traits: ["Command"])),
                .product(name: "Standard Library Extensions", package: "standard-library-extensions", condition: .when(traits: ["Command"])),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Rename Tests",
            dependencies: [
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "Text", package: "text", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Rename"),
                .product(name: "Standard Library Extensions", package: "standard-library-extensions", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Fork",
            dependencies: [
                .product(name: "ECMA 48", package: "ecma-48", condition: .when(traits: ["Command"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager Model", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Compiler", package: "compiler", condition: .when(traits: ["Command"])),
                .product(name: "Compiler Symbol Graph", package: "compiler-symbol-graph", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Composition"),
                .target(name: "Fleet"),
                .target(name: "Fleet Sweep"),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "Text", package: "text", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
                .product(name: "Standard Library Extensions", package: "standard-library-extensions", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Fork Tests",
            dependencies: [
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Text", package: "text", condition: .when(traits: ["Command"])),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager Model", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Compiler", package: "compiler", condition: .when(traits: ["Command"])),
                .product(name: "Compiler Symbol Graph", package: "compiler-symbol-graph", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Composition"),
                .target(name: "Fleet Fork"),
                .target(name: "Fleet"),
                .target(name: "Fleet Sweep"),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Command",
            dependencies: [
                .product(name: "ECMA 48", package: "ecma-48", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Fanout"),
                .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
                .product(name: "Either", package: "either", condition: .when(traits: ["Command"])),
                .product(name: "Diagnostic", package: "diagnostic", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Readme"),
                .target(name: "Fleet Break"),
                .target(name: "Fleet Trap"),
                .target(name: "Fleet Reason"),
                .target(name: "Fleet Checkout"),
                .target(name: "Fleet Checkout Answer"),
                .target(name: "Fleet Linter Catalog"),
                .target(name: "Fleet Manifest"),
                .target(name: "Fleet Compare"),
                .product(name: "Guidance", package: "guidance", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Policy"),
                .product(name: "Lint Engine", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
                .target(name: "Fleet CI Canon"),
                .target(name: "Fleet CI Validation"),
                .target(name: "Fleet Composition"),
                .target(name: "Fleet Conformance"),
                .target(name: "Fleet Counted"),
                .target(name: "Fleet Coverage"),
                .target(name: "Fleet Fork"),
                .target(name: "Fleet Laws"),
                .target(name: "Fleet Index"),
                .target(name: "Fleet Limits"),
                .target(name: "Fleet Required"),
                .target(name: "Fleet Usage"),
                .target(name: "Fleet Waiver"),
                .product(name: "Compiler", package: "compiler", condition: .when(traits: ["Command"])),
                .product(name: "Compiler Symbol Graph", package: "compiler-symbol-graph", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Fleet Rename"),
                .target(name: "Fleet Repository Policy"),
                .target(name: "Fleet Shader"),
                .target(name: "Fleet Source"),
                .target(name: "Fleet Source Policy"),
                .target(name: "Fleet Source Workspace"),
                .target(name: "Fleet Standard"),
                .target(name: "Fleet Sweep"),
                .target(name: "Source Measurement"),
                .target(name: "Source Report"),
                .product(name: "Async", package: "async", condition: .when(traits: ["Command"])),
                .product(name: "Async Fanout", package: "async", condition: .when(traits: ["Command"])),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .product(name: "Command", package: "command", condition: .when(traits: ["Command"])),
                .product(name: "Console", package: "console", condition: .when(traits: ["Command"])),
                .product(name: "DWARF", package: "dwarf", condition: .when(traits: ["Command"])),
                .product(name: "Environment", package: "environment", condition: .when(traits: ["Command"])),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Git Client", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "IETF RFC 4648", package: "ietf-rfc-4648", condition: .when(traits: ["Command"])),
                .product(name: "ISO 8601-1", package: "iso-8601-1", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Kernel", package: "kernel", condition: .when(traits: ["Command"])),
                .product(name: "Object Code", package: "object-code", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager Model", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Process Current", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Thread", package: "thread", condition: .when(traits: ["Command"])),
                .product(name: "Time", package: "time", condition: .when(traits: ["Command"])),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .product(name: "Sweep", package: "sweep", condition: .when(traits: ["Command"])),
            ]
        ),
        .executableTarget(
            name: "Fleet Commit Writer",
            dependencies: [
                .product(name: "Byte", package: "byte"),
                .product(name: "File System", package: "file-system"),
                .product(name: "Process", package: "process"),
                .product(name: "Process Current", package: "process"),
            ]
        ),
        .testTarget(
            name: "Fleet Commit Writer Tests",
            dependencies: [
                .target(name: "Fleet Commit Writer"),
                .product(name: "File System", package: "file-system"),
            ]
        ),
        .plugin(
            name: "Fleet Commit",
            capability: .buildTool(),
            dependencies: [.target(name: "Fleet Commit Writer")],
            path: "Sources/Fleet Commit"
        ),
        .executableTarget(
            name: "Fleet CLI",
            dependencies: [
                .target(name: "Fleet Command"),
                .target(name: "Fleet"),
                .target(name: "Fleet Policy"),
                .target(name: "Rule Policy"),
            ],
            plugins: [.plugin(name: "Fleet Commit")]
        ),
        .target(
            name: "Fleet Policy",
            dependencies: [
                .target(name: "Fleet"),
                .product(name: "Guidance", package: "guidance", condition: .when(traits: ["Command"])),
                .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
                .product(name: "Tagged", package: "tagged", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Policy Tests",
            dependencies: [
                .target(name: "Fleet"),
                .target(name: "Fleet Policy"),
                .target(name: "Fleet Policy Test Support"),
                .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Rule Policy Tests",
            dependencies: [
                .target(name: "Fleet"),
                .target(name: "Fleet Policy"),
                .target(name: "Rule Policy"),
                .product(name: "Guidance", package: "guidance", condition: .when(traits: ["Command"])),
                .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Policy Test Support",
            dependencies: [
                .target(name: "Fleet"),
                .target(name: "Fleet Policy"),
            ]
        ),
        .target(
            name: "Rule Policy",
            dependencies: [
                .target(name: "Fleet"),
                .target(name: "Fleet Policy"),
                .target(name: "Linter Product Rules"),
                .target(name: "Linter Rule Rules"),
                .target(name: "Rule Definitions"),
                .target(name: "Rule Linter Rule Naming"),
                .product(name: "Guidance", package: "guidance", condition: .when(traits: ["Command"])),
                .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Tagged", package: "tagged", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Command Tests",
            dependencies: [
                .target(name: "Fleet Policy"),
                .target(name: "Fleet Policy Test Support"),
                .target(name: "Rule Policy"),
                .product(name: "Either", package: "either", condition: .when(traits: ["Command"])),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(
                    name: "Standard Library Extensions Test Support",
                    package: "standard-library-extensions",
                    condition: .when(traits: ["Command"])
                ),
                .target(name: "Fleet Conformance"),
                .product(name: "Environment", package: "environment", condition: .when(traits: ["Command"])),
                .product(name: "Process Current", package: "process", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Trap"),
                .product(name: "Tagged", package: "tagged", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Fork"),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Readme"),
                .product(name: "Object Code", package: "object-code", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Shader"),
                .target(name: "Fleet Sweep"),
                .target(name: "Fleet Break"),
                .product(name: "Kernel", package: "kernel", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Checkout"),
                .target(name: "Fleet Compare"),
                .target(name: "Fleet Coverage"),
                .target(name: "Fleet Reason"),
                .product(name: "Guidance", package: "guidance", condition: .when(traits: ["Command"])),
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Source"),
                .target(name: "Fleet Standard"),
                .target(name: "Rule Linter Rule Manifest"),
                .target(name: "Fleet Composition"),
                .target(name: "Fleet Index"),
                .target(name: "Fleet Limits"),
                .target(name: "Fleet Required"),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Git Client", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "DWARF", package: "dwarf", condition: .when(traits: ["Command"])),
                .product(name: "Environment", package: "environment", condition: .when(traits: ["Command"])),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .target(name: "Fleet CI Canon"),
                .target(name: "Fleet CI Validation"),
                .target(name: "Linter Rule Rules"),
                .target(name: "Fleet Command"),
                .target(name: "Fleet Counted"),
                .target(name: "Fleet"),
                .target(name: "Fleet Repository Policy"),
                .target(name: "Fleet Source Policy"),
                .target(name: "Fleet Source Profile"),
                .target(name: "Source Repair"),
                .target(name: "Source Report"),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Rule", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Command", package: "command", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager Model", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Thread", package: "thread", condition: .when(traits: ["Command"])),
                .product(name: "Compiler", package: "compiler", condition: .when(traits: ["Command"])),
                .product(name: "Compiler Symbol Graph", package: "compiler-symbol-graph", condition: .when(traits: ["Command"])),
                .product(name: "Sweep", package: "sweep", condition: .when(traits: ["Command"])),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
            ],
            resources: [.process("Repository/Fixtures")],
            plugins: [.plugin(name: "Fleet Commit")]
        ),
    ],
    swiftLanguageModes: [.v6]
)

let linterRuleTargets: [Target] = [
    .target(
        name: "Rule Linter Rule Architecture",
        dependencies: [
            .target(name: "Fleet Policy"),
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .target(name: "Rule Definitions"),
            .target(name: "Rule Linter Rule Adapter"),
            .target(name: "Fleet"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Manifest"),
            .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Naming",
        dependencies: [
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .target(name: "Rule Definitions"),
            .target(name: "Fleet Policy"),
            .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
            .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
            .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Foundation",
        dependencies: [
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .target(name: "Rule Definitions"),
            .target(name: "Rule Linter Rule Adapter"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Framework",
        dependencies: [
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .target(name: "Rule Definitions"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Byte",
        dependencies: [
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .target(name: "Rule Definitions"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Closure",
        dependencies: [
            .target(name: "Rule Definitions"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Idiom",
        dependencies: [
            .target(name: "Rule Definitions"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Manifest",
        dependencies: [
            .target(name: "Fleet Manifest"),
            .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Package", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Definitions"),
            .target(name: "Fleet"),
            .target(name: "Fleet Repository Policy"),
            .product(name: "Console", package: "console", condition: .when(traits: ["Command"])),
            .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Package Manager Model", package: "package-manager", condition: .when(traits: ["Command"])),
            .product(name: "Package Graph Syntax", package: "package-graph", condition: .when(traits: ["Command"])),
            .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
            .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Memory",
        dependencies: [
            .target(name: "Rule Definitions"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Concurrency",
        dependencies: [
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .target(name: "Rule Definitions"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Allocation",
        dependencies: [
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .target(name: "Rule Definitions"),
            .target(name: "Fleet"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Manifest"),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Platform",
        dependencies: [
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
            .target(name: "Rule Definitions"),
            .target(name: "Fleet"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Manifest"),
            .target(name: "Rule Linter Rule Naming"),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Structure",
        dependencies: [
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .target(name: "Rule Definitions"),
            .target(name: "Fleet"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Manifest"),
            .product(name: "Lint Rule Structure", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
            .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
            .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Testing",
        dependencies: [
            .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
            .target(name: "Rule Definitions"),
            .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Manifest"),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Throws",
        dependencies: [
            .target(name: "Rule Definitions"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Try",
        dependencies: [
            .target(name: "Rule Definitions"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Unchecked",
        dependencies: [
            .target(name: "Rule Definitions"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Raw Value",
        dependencies: [
            .target(name: "Rule Definitions"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Cardinal",
        dependencies: [
            .target(name: "Rule Definitions"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "SwiftOperators", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Linter Rule Rules",
        dependencies: [
            .target(name: "Fleet Policy"),
            .target(name: "Fleet"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Architecture"),
            .target(name: "Rule Linter Rule Naming"),
            .target(name: "Rule Linter Rule Foundation"),
            .target(name: "Rule Linter Rule Framework"),
            .target(name: "Rule Linter Rule Byte"),
            .target(name: "Rule Linter Rule Closure"),
            .target(name: "Rule Linter Rule Idiom"),
            .target(name: "Rule Linter Rule Manifest"),
            .target(name: "Rule Linter Rule Memory"),
            .target(name: "Rule Linter Rule Concurrency"),
            .target(name: "Rule Linter Rule Allocation"),
            .target(name: "Rule Linter Rule Platform"),
            .target(name: "Rule Linter Rule Product"),
            .target(name: "Rule Linter Rule Seam"),
            .target(name: "Rule Linter Rule Structure"),
            .target(name: "Rule Linter Rule Testing"),
            .target(name: "Rule Linter Rule Throws"),
            .target(name: "Rule Linter Rule Try"),
            .target(name: "Rule Linter Rule Unchecked"),
            .target(name: "Rule Linter Rule Raw Value"),
            .target(name: "Rule Linter Rule Cardinal"),
            .product(name: "Lint Rule", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Architecture Tests",
        dependencies: [
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .target(name: "Fleet"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Architecture"),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Naming Tests",
        dependencies: [
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Naming"),
            .product(name: "Lint Engine", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Text", package: "text", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Foundation Tests",
        dependencies: [
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Foundation"),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Framework Tests",
        dependencies: [
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Framework"),
            .product(name: "Lint Rule Testing", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Byte Tests",
        dependencies: [
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Byte"),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Closure Tests",
        dependencies: [
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Closure"),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Idiom Tests",
        dependencies: [
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Idiom"),
            .product(name: "Lint Engine", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Text", package: "text", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Manifest Tests",
        dependencies: [
            .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Package", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Definitions"),
            .product(name: "Text", package: "text", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Fleet"),
            .target(name: "Rule Linter Rule Manifest"),
            .product(name: "Lint Engine", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Memory Tests",
        dependencies: [
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Memory"),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Concurrency Tests",
        dependencies: [
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Concurrency"),
            .product(name: "Lint Engine", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Text", package: "text", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Platform Tests",
        dependencies: [
            .target(name: "Rule Linter Rule Manifest"),
            .product(name: "Text", package: "text", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .target(name: "Fleet"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Platform"),
            .product(name: "Lint Rule Testing", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Allocation Tests",
        dependencies: [
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Allocation"),
            .target(name: "Fleet"),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Structure Tests",
        dependencies: [
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Structure"),
            .product(name: "Lint Rule Structure", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Testing", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Testing Tests",
        dependencies: [
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Testing"),
            .product(name: "Lint Rule Testing", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Text", package: "text", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Throws Tests",
        dependencies: [
            .product(name: "Text", package: "text", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Engine", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Throws"),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Try Tests",
        dependencies: [
            .product(name: "Text", package: "text", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Try"),
            .product(name: "Lint Engine", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Unchecked Tests",
        dependencies: [
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Unchecked"),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Raw Value Tests",
        dependencies: [
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Raw Value"),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Cardinal Tests",
        dependencies: [
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Cardinal"),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Linter Rule Rules Tests",
        dependencies: [
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Linter Rule Rules"),
            .target(name: "Fleet"),
            .target(name: "Rule Linter Rule Architecture"),
            .target(name: "Rule Linter Rule Manifest"),
            .target(name: "Rule Linter Rule Naming"),
            .target(name: "Rule Linter Rule Raw Value"),
            .target(name: "Rule Linter Rule Structure"),
            .target(name: "Rule Linter Rule Testing"),
            .product(name: "Lint Rule", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Seam",
        dependencies: [
            .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
            .target(name: "Rule Definitions"),
            .target(name: "Rule Linter Rule Manifest"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Seam Tests",
        dependencies: [
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Seam"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Adapter",
        dependencies: [
            .target(name: "Rule Definitions"),
            .target(name: "Rule Linter Rule Seam"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Adapter Tests",
        dependencies: [
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Adapter"),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Definitions",
        dependencies: [
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Fleet Policy"),
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .target(name: "Fleet"),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Definitions", package: "lint", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Definitions Tests",
        dependencies: [
            .target(name: "Rule Definitions"),
            .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule SQL",
        dependencies: [
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Definitions"),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule SQL Tests",
        dependencies: [
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Definitions"),
            .target(name: "Rule Linter Rule SQL"),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule View",
        dependencies: [
            .target(name: "Rule Definitions"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule View Tests",
        dependencies: [
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule View"),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Feature",
        dependencies: [
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .target(name: "Rule Definitions"),
            .target(name: "Rule Linter Rule Seam"),
            .target(name: "Rule Linter Rule View"),
            .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Feature Tests",
        dependencies: [
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Feature"),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Rule Linter Rule Product",
        dependencies: [
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .target(name: "Rule Definitions"),
            .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Adapter"),
            .target(name: "Rule Linter Rule Manifest"),
            .target(name: "Rule Linter Rule Seam"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Rule Linter Rule Product Tests",
        dependencies: [
            .target(name: "Rule Linter Rule Manifest"),
            .product(name: "Text", package: "text", condition: .when(traits: ["Command"])),
            .target(name: "Rule Linter Rule Product"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule", package: "lint", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Linter Product Rules",
        dependencies: [
            .target(name: "Rule Linter Rule Manifest"),
            .target(name: "Rule Linter Rule Architecture"),
            .target(name: "Rule Linter Rule Adapter"),
            .target(name: "Rule Linter Rule Feature"),
            .target(name: "Rule Linter Rule Naming"),
            .target(name: "Rule Linter Rule Product"),
            .target(name: "Rule Linter Rule Seam"),
            .target(name: "Rule Linter Rule SQL"),
            .target(name: "Rule Linter Rule View"),
            .target(name: "Linter Rule Rules"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Linter Product Rules Tests",
        dependencies: [
            .product(name: "Lint Rule Structure", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Rule Definitions"),
            .target(name: "Rule Linter Rule Closure"),
            .target(name: "Rule Linter Rule Framework"),
            .target(name: "Rule Linter Rule Structure"),
            .target(name: "Rule Linter Rule Testing"),
            .target(name: "Rule Linter Rule Throws"),
            .target(name: "Linter Product Rules"),
            .target(name: "Linter Rule Rules"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Rule Test Support", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .target(
        name: "Fleet Linter Catalog",
        dependencies: [
            .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            .target(name: "Fleet"),
            .target(name: "Fleet Policy"),
            .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
            .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
            .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
        ]
    ),
    .testTarget(
        name: "Fleet Linter Catalog Tests",
        dependencies: [
            .target(name: "Fleet Policy"),
            .target(name: "Fleet Policy Test Support"),
            .target(name: "Rule Policy"),
            .target(name: "Fleet Linter Catalog"),
            .target(name: "Rule Linter Rule Architecture"),
            .target(name: "Rule Linter Rule Manifest"),
            .target(name: "Rule Linter Rule Naming"),
            .target(name: "Rule Linter Rule SQL"),
            .target(name: "Fleet"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .target(name: "Linter Rule Rules"),
        ]
    ),
]
package.targets += linterRuleTargets
for target in package.targets where ![.system, .binary, .plugin, .macro].contains(target.type) {
    target.swiftSettings =
        (target.swiftSettings ?? []) + [
            .strictMemorySafety(),
            .enableUpcomingFeature("ExistentialAny"),
            .enableUpcomingFeature("InternalImportsByDefault"),
            .enableUpcomingFeature("MemberImportVisibility"),
            .enableUpcomingFeature("NonisolatedNonsendingByDefault"),
            .enableUpcomingFeature("InferIsolatedConformances"),
            .enableExperimentalFeature("Lifetimes"),
            .treatAllWarnings(as: .error),
        ]
}
