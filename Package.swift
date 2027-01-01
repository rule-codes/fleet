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
            description: "The command as a library, the engines and all else beside the products Fleet, Fleet Checkout and Fleet Manifest.",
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
        .package(url: "https://github.com/rule-codes/clock", branch: "main"),
        .package(url: "https://github.com/rule-codes/text", branch: "main", traits: ["Byte"]),
        .package(url: "https://github.com/rule-codes/tagged", branch: "main"),
        .package(
            url: "https://github.com/rule-codes/shader-compiler",
            branch: "main",
            traits: [.trait(name: "Package", condition: .when(traits: ["Command"]))]
        ),
        .package(url: "https://github.com/rule-codes/compiler", branch: "main"),
        .package(
            url: "https://github.com/rule-codes/compiler-symbol",
            branch: "main",
            traits: [
                .trait(name: "Index", condition: .when(traits: ["Command"])),
                .trait(name: "Usage", condition: .when(traits: ["Command"])),
            ]
        ),
        .package(url: "https://github.com/swiftlang/swift-syntax.git", "604.0.0"..<"605.0.0"),
        .package(
            url: "https://github.com/rule-codes/standard-library-extensions",
            branch: "main"
        ),
        .package(url: "https://github.com/rule-codes/async", branch: "main"),
        .package(url: "https://github.com/rule-codes/either", branch: "main"),
        .package(url: "https://github.com/rule-codes/diagnostic", branch: "main"),
        .package(url: "https://github.com/rule-codes/lint", branch: "main", traits: ["Rule", "Runner"]),
        .package(
            url: "https://github.com/rule-codes/source",
            branch: "main",
            traits: [.trait(name: "SwiftSyntax", condition: .when(traits: ["Command"]))]
        ),
        .package(url: "https://github.com/rule-codes/iso-8601-1", branch: "main"),
        .package(url: "https://github.com/rule-codes/iso-4217", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-4648", branch: "main"),
        .package(url: "https://github.com/rule-codes/ietf-rfc-9923", branch: "main"),
        .package(url: "https://github.com/rule-codes/iso-9945", branch: "main", traits: ["ShellCommandLanguage"]),
        .package(url: "https://github.com/rule-codes/ietf-rfc-3986", branch: "main"),
        .package(url: "https://github.com/rule-codes/nist-fips-180", branch: "main"),
        .package(url: "https://github.com/rule-codes/dwarf", branch: "main"),
        .package(url: "https://github.com/rule-codes/ecma-48", branch: "main"),
        .package(url: "https://github.com/rule-codes/object-code", branch: "main"),
        .package(url: "https://github.com/rule-codes/command", branch: "main"),
        .package(url: "https://github.com/rule-codes/console", branch: "main"),
        .package(url: "https://github.com/rule-codes/environment", branch: "main"),
        .package(url: "https://github.com/rule-codes/file-system", branch: "main", traits: ["Threads"]),
        .package(url: "https://github.com/rule-codes/git", branch: "main", traits: ["JSON"]),
        .package(url: "https://github.com/rule-codes/json", branch: "main", traits: ["Macros", "Version"]),
        .package(url: "https://github.com/rule-codes/kernel", branch: "main"),
        .package(url: "https://github.com/rule-codes/benchmark", branch: "main", traits: [.trait(name: "Suite", condition: .when(traits: ["Command"]))]),
        .package(url: "https://github.com/rule-codes/package-manager", branch: "main", traits: ["SwiftSyntax"]),
        .package(url: "https://github.com/rule-codes/package", branch: "main"),
        .package(url: "https://github.com/rule-codes/graph", branch: "main", traits: ["Algorithms"]),
        .package(url: "https://github.com/rule-codes/path", branch: "main"),
        .package(url: "https://github.com/rule-codes/time", branch: "main"),
        .package(url: "https://github.com/rule-codes/process", branch: "main"),
        .package(url: "https://github.com/rule-codes/product", branch: "main", traits: ["Macro"]),
        .package(url: "https://github.com/rule-codes/sweep", branch: "main"),
        .package(
            url: "https://github.com/rule-codes/test",
            branch: "main",
            traits: [.trait(name: "Mutation", condition: .when(traits: ["Command"])), .trait(name: "Stream", condition: .when(traits: ["Command"]))]
        ),
        .package(url: "https://github.com/rule-codes/thread", branch: "main"),
        .package(url: "https://github.com/rule-codes/version", branch: "main", traits: ["Parser"]),
        .package(url: "https://github.com/rule-codes/guidance", branch: "main"),
        .package(url: "https://github.com/rule-codes/rule", branch: "main"),
        .package(url: "https://github.com/rule-codes/markdown", branch: "main"),
        .package(url: "https://github.com/rule-codes/whatwg-dom", branch: "main", traits: [.trait(name: "Forest", condition: .when(traits: ["Command"]))]),
        .package(url: "https://github.com/rule-codes/whatwg-html", branch: "main", traits: [.trait(name: "Tree", condition: .when(traits: ["Command"]))]),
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
                .product(name: "Git", package: "git"),
                .product(name: "Product Macro", package: "product"),
                .product(name: "Cardinal", package: "cardinal"),
                .product(name: "JSON", package: "json"),
                .product(name: "Standard Library Extensions", package: "standard-library-extensions"),
            ]
        ),
        .target(
            name: "Fleet Fanout",
            dependencies: [
                .product(name: "Async Fanout", package: "async", condition: .when(traits: ["Command"])),
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .product(name: "Kernel System", package: "kernel", condition: .when(traits: ["Command"])),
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
                .product(name: "Package Manager Syntax", package: "package-manager"),
                .product(name: "File System", package: "file-system"),
                .product(name: "Git", package: "git"),
                .product(name: "Path", package: "path"),
                .target(name: "Fleet"),
                .target(name: "Fleet Checkout"),
                .product(name: "SwiftParser", package: "swift-syntax"),
                .product(name: "SwiftSyntax", package: "swift-syntax"),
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
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions", condition: .when(traits: ["Command"])),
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
                .product(name: "Package Manager Syntax", package: "package-manager", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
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
                .product(name: "Source Swift", package: "source", condition: .when(traits: ["Command"])),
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
                .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Rule Scope", package: "lint", condition: .when(traits: ["Command"])),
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
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions", condition: .when(traits: ["Command"])),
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
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet CI Canon Tests",
            dependencies: [
                .product(name: "Tagged", package: "tagged", condition: .when(traits: ["Command"])), .target(name: "Fleet"), .target(name: "Fleet CI Canon"),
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
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Source Swift Format Tests",
            dependencies: [
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Source Measurement"),
                .target(name: "Source Profile"),
                .target(name: "Source Swift Format"),
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Source Policy Tests",
            dependencies: [
                .target(name: "Fleet Policy"),
                .target(name: "Fleet Policy Test Support"),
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
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986", condition: .when(traits: ["Command"])),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
            ]
        ),
        .testTarget(
            name: "Fleet Shader Tests",
            dependencies: [
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986", condition: .when(traits: ["Command"])),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .target(name: "Fleet Shader"),
            ]
        ),
        .target(
            name: "Fleet Composition",
            dependencies: [
                .product(name: "Package Manager Syntax", package: "package-manager", condition: .when(traits: ["Command"])),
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
                .product(name: "Standard Library Extensions Test Support", package: "standard-library-extensions", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Sweep",
            dependencies: [
                .product(name: "Source Swift", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source", package: "source", condition: .when(traits: ["Command"])),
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
                .product(name: "Benchmark", package: "benchmark", condition: .when(traits: ["Command"])),
                .product(name: "Benchmark Suite", package: "benchmark", condition: .when(traits: ["Command"])),
                .product(name: "Source Swift", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager Syntax", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Tagged", package: "tagged", condition: .when(traits: ["Command"])),
                .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Counted Tests",
            dependencies: [
                .product(name: "Benchmark", package: "benchmark", condition: .when(traits: ["Command"])),
                .product(name: "Benchmark Suite", package: "benchmark", condition: .when(traits: ["Command"])),
                .product(name: "Source Swift", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Counted"),
                .target(name: "Fleet"),
            ]
        ),
        .target(
            name: "Fleet Reason",
            dependencies: [
                .product(name: "Source Identity", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source", package: "source", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Reason Tests",
            dependencies: [
                .product(name: "Source Identity", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source", package: "source", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Reason"),
                .target(name: "Fleet"),
            ]
        ),
        .target(
            name: "Fleet Coverage",
            dependencies: [
                .product(name: "ECMA 48", package: "ecma-48", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Test", package: "test", condition: .when(traits: ["Command"])),
                .product(name: "Test Coverage", package: "test", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Coverage Tests",
            dependencies: [
                .target(name: "Fleet Coverage"),
                .target(name: "Fleet"),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Test", package: "test", condition: .when(traits: ["Command"])),
                .product(name: "Test Coverage", package: "test", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Trap",
            dependencies: [
                .product(name: "Source Identity", package: "source", condition: .when(traits: ["Command"])),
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
                .product(name: "Source Identity", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Trap"),
                .target(name: "Fleet"),
                .target(name: "Fleet Reason"),
            ]
        ),
        .target(
            name: "Fleet Laws",
            dependencies: [
                .product(name: "Source Swift", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source", package: "source", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Counted"),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Test", package: "test", condition: .when(traits: ["Command"])),
                .product(name: "Test Coverage", package: "test", condition: .when(traits: ["Command"])),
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
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Test", package: "test", condition: .when(traits: ["Command"])),
                .product(name: "Test Coverage", package: "test", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Standard",
            dependencies: [
                .target(name: "Fleet"),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
                .product(name: "WHATWG DOM", package: "whatwg-dom", condition: .when(traits: ["Command"])),
                .product(name: "WHATWG DOM Forest", package: "whatwg-dom", condition: .when(traits: ["Command"])),
                .product(name: "WHATWG HTML", package: "whatwg-html", condition: .when(traits: ["Command"])),
                .product(name: "WHATWG HTML Tree", package: "whatwg-html", condition: .when(traits: ["Command"])),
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
                .product(name: "Package Manager Syntax", package: "package-manager", condition: .when(traits: ["Command"])),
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
            name: "Fleet Required",
            dependencies: [
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "Compiler Symbol Index", package: "compiler-symbol", condition: .when(traits: ["Command"])),
                .product(name: "Compiler", package: "compiler", condition: .when(traits: ["Command"])),
                .product(name: "Compiler Symbol Graph", package: "compiler-symbol", condition: .when(traits: ["Command"])),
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
                .product(name: "Test", package: "test", condition: .when(traits: ["Command"])),
                .product(name: "Test Apple Stream", package: "test", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Limits Tests",
            dependencies: [
                .target(name: "Fleet Limits"),
                .target(name: "Fleet"),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Test", package: "test", condition: .when(traits: ["Command"])),
                .product(name: "Test Apple Stream", package: "test", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Required Tests",
            dependencies: [
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Required"),
                .target(name: "Fleet"),
                .product(name: "Compiler Symbol Index", package: "compiler-symbol", condition: .when(traits: ["Command"])),
                .product(name: "Compiler", package: "compiler", condition: .when(traits: ["Command"])),
                .product(name: "Compiler Symbol Graph", package: "compiler-symbol", condition: .when(traits: ["Command"])),
                .product(name: "Text", package: "text", condition: .when(traits: ["Command"])),
            ]
        ),
        .target(
            name: "Fleet Rename",
            dependencies: [
                .product(name: "Source Swift", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source Swift Rename", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager Syntax", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .target(name: "Fleet"),
                .product(name: "Standard Library Extensions", package: "standard-library-extensions", condition: .when(traits: ["Command"])),
                .product(name: "SwiftParser", package: "swift-syntax", condition: .when(traits: ["Command"])),
                .product(name: "SwiftSyntax", package: "swift-syntax", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Rename Tests",
            dependencies: [
                .target(name: "Fleet"),
                .target(name: "Fleet Rename"),
            ]
        ),
        .target(
            name: "Fleet Fork",
            dependencies: [
                .product(name: "Package Manager Syntax", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "ECMA 48", package: "ecma-48", condition: .when(traits: ["Command"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager Model", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Compiler", package: "compiler", condition: .when(traits: ["Command"])),
                .product(name: "Compiler Symbol Graph", package: "compiler-symbol", condition: .when(traits: ["Command"])),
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
                .product(name: "Compiler Symbol Graph", package: "compiler-symbol", condition: .when(traits: ["Command"])),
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
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986", condition: .when(traits: ["Command"])),
                .product(name: "Benchmark", package: "benchmark", condition: .when(traits: ["Command"])),
                .product(name: "Benchmark Suite", package: "benchmark", condition: .when(traits: ["Command"])),
                .product(name: "Source Swift", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source Swift Safety", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source Swift Conformance", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source Swift Rename", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source Identity", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager Syntax", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "ECMA 48", package: "ecma-48", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Fanout"),
                .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
                .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
                .product(name: "Either", package: "either", condition: .when(traits: ["Command"])),
                .product(name: "Diagnostic", package: "diagnostic", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Readme"),
                .product(name: "Test Mutation", package: "test", condition: .when(traits: ["Command"])),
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
                .target(name: "Fleet Counted"),
                .target(name: "Fleet Coverage"),
                .product(name: "Test", package: "test", condition: .when(traits: ["Command"])),
                .product(name: "Test Coverage", package: "test", condition: .when(traits: ["Command"])),
                .product(name: "Test Apple Stream", package: "test", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Fork"),
                .target(name: "Fleet Laws"),
                .product(name: "Compiler Symbol Index", package: "compiler-symbol", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Limits"),
                .target(name: "Fleet Required"),
                .product(name: "Compiler Symbol Graph Usage", package: "compiler-symbol", condition: .when(traits: ["Command"])),
                .product(name: "Compiler", package: "compiler", condition: .when(traits: ["Command"])),
                .product(name: "Compiler Symbol Graph", package: "compiler-symbol", condition: .when(traits: ["Command"])),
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
                .product(name: "Shader Compiler", package: "shader-compiler", condition: .when(traits: ["Command"])),
                .product(name: "Shader Compiler Package", package: "shader-compiler", condition: .when(traits: ["Command"])),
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
                .product(name: "Git", package: "git"),
                .product(name: "Process", package: "process"),
                .product(name: "Process Current", package: "process"),
            ]
        ),
        .testTarget(
            name: "Fleet Commit Writer Tests",
            dependencies: [
                .target(name: "Fleet Commit Writer"),
                .product(name: "Git", package: "git"),
                .product(name: "File System", package: "file-system"),
            ]
        ),
        .plugin(
            name: "Fleet Commit",
            capability: .buildTool(),
            dependencies: [.target(name: "Fleet Commit Writer")],
            path: "Sources/Fleet Commit"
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
        .target(
            name: "Fleet Policy Test Support",
            dependencies: [
                .target(name: "Fleet"),
                .target(name: "Fleet Policy"),
                .product(name: "Guidance", package: "guidance", condition: .when(traits: ["Command"])),
                .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Rule", package: "rule", condition: .when(traits: ["Command"])),
                .product(name: "Tagged", package: "tagged", condition: .when(traits: ["Command"])),
            ]
        ),
        // The tests of `secrets --run` compile against Valgrind's header and run under Valgrind: this provider is what
        // `rule codes libraries` installs on a Linux runner.
        .systemLibrary(name: "Fleet Valgrind Shims", providers: [.apt(["valgrind"])]),
        .target(
            name: "Fleet Command Test Support",
            dependencies: [
                .product(name: "Clock Concurrency", package: "clock", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Policy"),
                .target(name: "Fleet Policy Test Support"),
                .product(name: "Environment", package: "environment", condition: .when(traits: ["Command"])),
                .product(name: "Process Current", package: "process", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Composition"),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Git Client", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Command"),
                .target(name: "Fleet"),
                .product(name: "Command", package: "command", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager Model", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
            ],
            plugins: [.plugin(name: "Fleet Commit")]
        ),
        .testTarget(
            name: "Fleet Command Sweep Tests",
            dependencies: [
                .target(name: "Fleet Policy"),
                .target(name: "Fleet Policy Test Support"),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(
                    name: "Standard Library Extensions Test Support",
                    package: "standard-library-extensions",
                    condition: .when(traits: ["Command"])
                ),
                .product(name: "Environment", package: "environment", condition: .when(traits: ["Command"])),
                .product(name: "Process Current", package: "process", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Readme"),
                .target(name: "Fleet Shader"),
                .target(name: "Fleet Sweep"),
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Composition"),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Git Client", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Command"),
                .target(name: "Fleet"),
                .product(name: "Command", package: "command", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager Model", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Sweep", package: "sweep", condition: .when(traits: ["Command"])),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Command Test Support"),
            ]
        ),
        .testTarget(
            name: "Fleet Command Measurement Tests",
            dependencies: [
                .product(name: "Benchmark", package: "benchmark", condition: .when(traits: ["Command"])),
                .product(name: "Benchmark Suite", package: "benchmark", condition: .when(traits: ["Command"])),
                .product(name: "Source Swift", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source Identity", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source", package: "source", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Policy"),
                .product(
                    name: "Standard Library Extensions Test Support",
                    package: "standard-library-extensions",
                    condition: .when(traits: ["Command"])
                ),
                .product(name: "Environment", package: "environment", condition: .when(traits: ["Command"])),
                .product(name: "Tagged", package: "tagged", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Fork"),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Test Mutation", package: "test", condition: .when(traits: ["Command"])),
                .product(name: "Test", package: "test", condition: .when(traits: ["Command"])),
                .product(name: "Test Coverage", package: "test", condition: .when(traits: ["Command"])),
                .product(name: "Test Apple Stream", package: "test", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Reason"),
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Source"),
                .target(name: "Fleet Composition"),
                .target(name: "Fleet Limits"),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Git Client", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Command"),
                .target(name: "Fleet Counted"),
                .target(name: "Fleet"),
                .product(name: "Command", package: "command", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager Model", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Compiler", package: "compiler", condition: .when(traits: ["Command"])),
                .product(name: "Compiler Symbol Graph", package: "compiler-symbol", condition: .when(traits: ["Command"])),
                .product(name: "Sweep", package: "sweep", condition: .when(traits: ["Command"])),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Command Test Support"),
                .product(name: "Diagnostic", package: "diagnostic", condition: .when(traits: ["Command"])),
                .product(name: "Standard Library Extensions", package: "standard-library-extensions", condition: .when(traits: ["Command"])),
                .target(name: "Source Measurement"),
            ]
        ),
        .testTarget(
            name: "Fleet Command Lint Tests",
            dependencies: [
                .product(name: "Clock Concurrency", package: "clock", condition: .when(traits: ["Command"])),
                .product(name: "Source Swift", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source Swift Safety", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source Identity", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source", package: "source", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Policy"),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(
                    name: "Standard Library Extensions Test Support",
                    package: "standard-library-extensions",
                    condition: .when(traits: ["Command"])
                ),
                .product(name: "Environment", package: "environment", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Checkout"),
                .target(name: "Fleet Compare"),
                .target(name: "Fleet Reason"),
                .product(name: "Guidance", package: "guidance", condition: .when(traits: ["Command"])),
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Source"),
                .target(name: "Fleet Composition"),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Git Client", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .target(name: "Fleet CI Canon"),
                .target(name: "Fleet Command"),
                .target(name: "Fleet"),
                .target(name: "Fleet Source Policy"),
                .target(name: "Fleet Source Profile"),
                .target(name: "Source Repair"),
                .target(name: "Source Report"),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Command", package: "command", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager Model", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Thread", package: "thread", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Command Test Support"),
            ]
        ),
        .testTarget(
            name: "Fleet Command Release Tests",
            dependencies: [
                .product(name: "Clock Concurrency", package: "clock", condition: .when(traits: ["Command"])),
                .product(name: "Source Swift", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source", package: "source", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Policy"),
                .target(name: "Fleet Policy Test Support"),
                .product(name: "Either", package: "either", condition: .when(traits: ["Command"])),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(
                    name: "Standard Library Extensions Test Support",
                    package: "standard-library-extensions",
                    condition: .when(traits: ["Command"])
                ),
                .product(name: "Environment", package: "environment", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Readme"),
                .target(name: "Fleet Sweep"),
                .target(name: "Fleet Composition"),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Git Client", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .target(name: "Fleet CI Validation"),
                .target(name: "Fleet Command"),
                .target(name: "Fleet Counted"),
                .target(name: "Fleet"),
                .product(name: "Command", package: "command", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Package Manager Model", package: "package-manager", condition: .when(traits: ["Command"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Thread", package: "thread", condition: .when(traits: ["Command"])),
                .product(name: "Sweep", package: "sweep", condition: .when(traits: ["Command"])),
                .product(name: "Version", package: "version", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Command Test Support"),
                .product(name: "Package", package: "package", condition: .when(traits: ["Command"])),
            ]
        ),
        .testTarget(
            name: "Fleet Command Tests",
            dependencies: [
                .target(name: "Fleet Valgrind Shims", condition: .when(platforms: [.linux], traits: ["Command"])),
                .product(name: "IETF RFC 3986", package: "ietf-rfc-3986", condition: .when(traits: ["Command"])),
                .product(name: "Benchmark", package: "benchmark", condition: .when(traits: ["Command"])),
                .product(name: "Benchmark Suite", package: "benchmark", condition: .when(traits: ["Command"])),
                .product(name: "Source Swift", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source Swift Conformance", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source Identity", package: "source", condition: .when(traits: ["Command"])),
                .product(name: "Source", package: "source", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Manifest"),
                .target(name: "Fleet Policy"),
                .product(name: "NIST FIPS 180", package: "nist-fips-180", condition: .when(traits: ["Command"])),
                .product(
                    name: "Standard Library Extensions Test Support",
                    package: "standard-library-extensions",
                    condition: .when(traits: ["Command"])
                ),
                .product(name: "Environment", package: "environment", condition: .when(traits: ["Command"])),
                .product(name: "Process Current", package: "process", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Trap"),
                .product(name: "Tagged", package: "tagged", condition: .when(traits: ["Command"])),
                .product(name: "Path", package: "path", condition: .when(traits: ["Command"])),
                .product(name: "Object Code", package: "object-code", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Shader"),
                .target(name: "Fleet Sweep"),
                .product(name: "Kernel", package: "kernel", condition: .when(traits: ["Command"])),
                .product(name: "Test", package: "test", condition: .when(traits: ["Command"])),
                .product(name: "Test Coverage", package: "test", condition: .when(traits: ["Command"])),
                .product(name: "Test Apple Stream", package: "test", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Reason"),
                .product(name: "Cardinal", package: "cardinal", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Source"),
                .target(name: "Fleet Standard"),
                .target(name: "Fleet Composition"),
                .product(name: "Compiler Symbol Index", package: "compiler-symbol", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Limits"),
                .target(name: "Fleet Required"),
                .product(name: "Git", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "Git Client", package: "git", condition: .when(traits: ["Command"])),
                .product(name: "DWARF", package: "dwarf", condition: .when(traits: ["Command"])),
                .product(name: "File System", package: "file-system", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Command"),
                .target(name: "Fleet Counted"),
                .target(name: "Fleet"),
                .target(name: "Fleet Repository Policy"),
                .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
                .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
                .product(name: "Command", package: "command", condition: .when(traits: ["Command"])),
                .product(name: "JSON", package: "json", condition: .when(traits: ["Command"])),
                .product(name: "Process", package: "process", condition: .when(traits: ["Command"])),
                .product(name: "Compiler", package: "compiler", condition: .when(traits: ["Command"])),
                .product(name: "Compiler Symbol Graph", package: "compiler-symbol", condition: .when(traits: ["Command"])),
                .target(name: "Fleet Command Test Support"),
            ],
            resources: [.process("Repository/Fixtures")]
        ),
    ],
    swiftLanguageModes: [.v6]
)

let linterCatalogTargets: [Target] = [
    .target(
        name: "Fleet Linter Catalog",
        dependencies: [
            .product(name: "Product Macro", package: "product", condition: .when(traits: ["Command"])),
            .target(name: "Fleet"),
            .target(name: "Fleet Policy"),
            .product(name: "Byte", package: "byte", condition: .when(traits: ["Command"])),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Rule", package: "rule", condition: .when(traits: ["Command"])),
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
            .target(name: "Fleet Linter Catalog"),
            .target(name: "Fleet"),
            .product(name: "Lint", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Lint Place", package: "lint", condition: .when(traits: ["Command"])),
            .product(name: "Rule", package: "rule", condition: .when(traits: ["Command"])),
        ]
    ),
]
package.targets += linterCatalogTargets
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
