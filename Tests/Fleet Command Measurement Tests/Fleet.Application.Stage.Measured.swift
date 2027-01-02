#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import JSON
    import Fleet
    import Fleet_Fork
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Stage {
        struct Measured {
            let stage: Fleet.Application.Stage
            let baseline: Swift.String
        }
    }

    extension Fleet.Application.Stage.Measured {
        static let library =
            "// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"m\", products: [.library(name: \"M\", targets: [\"M\"])], targets: [.target(name: \"M\")])\n"

        static let tested = library.replacing(".target(name: \"M\")", with: ".target(name: \"M\"), .testTarget(name: \"M Tests\", path: \"Tests/M Tests\")")

        private static let swift = """
            mkdir -p "$TMPDIR/answers"
            case "$*" in
                *dump-package* | *describe*) PATH=${PATH#*:}; export PATH; exec swift "$@" ;;
                *--show-bin-path*)
                    [ -e "$TMPDIR/answers/pathless" ] && { echo Building; exit 0; }
                    rm -rf "$PWD/bin"; mkdir -p "$PWD/bin"
                    for file in "$TMPDIR"/programs/*; do [ -e "$file" ] && cp "$file" "$PWD/bin/" && chmod +x "$PWD/bin/${file##*/}"; done
                    [ "$(uname)" != Darwin ] || for file in "$PWD"/bin/*-test-runner; do
                    [ -e "$file" ] || continue
                    name=${file##*/}; name=${name%-test-runner}
                    mkdir -p "$PWD/bin/$name.xctest/Contents/MacOS" && mv "$file" "$PWD/bin/$name.xctest/Contents/MacOS/$name"
                done
                echo Building; echo "$PWD/bin" ;;
                "test list"*) verb=list ;;
                *" benchmark "*) verb=benchmark ;;
                "build --build-tests"*) verb=tests ;;
                *) verb=$1 ;;
            esac
            case "$PWD/" in */original/*) side=original ;; *) side=fork ;; esac
            if [ -n "$verb" ] && [ -e "$TMPDIR/answers/$verb" ]; then . "$TMPDIR/answers/$verb"; fi
            """

        static let program = """
            #!/bin/sh
            case "$0" in */original/*) side=original; each=4 ;; *) side=fork; each=6 ;; esac
            """

        static let counting = program + "\necho \"{\\\"allocations\\\": $each, \\\"cpu\\\": 5, \\\"wall\\\": 7}\" >> \"$RULE_FORK_EVAL\"\n"

        #if os(macOS)
            private static func toolchain(of stage: Fleet.Application.Stage) async throws {
                let folder = "\(stage.root)/toolchain"
                try stage.tool(
                    "xcrun",
                    #"case "$*" in "-f swift") echo '\#(folder)/bin/swift' ;; "-f xctest") echo '\#(folder)/bin/xctest' ;; *) PATH=${PATH#*:}; export PATH; exec xcrun "$@" ;; esac"#
                )
                try await stage.program(
                    "#!/bin/sh\nfor word; do shift; case \"$word\" in DYLD_INSERT_LIBRARIES=*) ;; *) set -- \"$@\" \"$word\" ;; esac; done\nexec /usr/bin/env \"$@\"\n",
                    at: "bin/env"
                )
                try await stage.program("#!/bin/sh\nexec \"$3/Contents/MacOS/$(basename \"$3\" .xctest)\" \"$2\"\n", at: "toolchain/bin/xctest")
                try await stage.program("#!/bin/sh\nexec \"$5\" --testing-library \"$7\" --filter \"$4\"\n", at: "toolchain/libexec/swift/pm/swiftpm-testing-helper")
            }
        #endif

        init(original: [Swift.String: Swift.String], fork: [Swift.String: Swift.String], programs: [Swift.String: Swift.String] = [:]) async throws {
            stage = try .init()
            #if os(macOS)
                try await Self.toolchain(of: stage)
            #endif
            try stage.tool("swift", Self.swift)
            try stage.tool("clang", #"[ -s "$4" ]"#)
            try stage.tool("valgrind", #"[ "$1" = --version ] || exit 1"#)
            for (folder, files) in [("upstream/m", original), ("checkout", fork)] {
                for (file, text) in ["Package.swift": Self.library, "Sources/M/M.swift": "public enum M {}\npublic struct Box {}\n"].merging(files, uniquingKeysWith: { $1 }) {
                    try stage.write(text, to: "\(folder)/\(file)")
                }
            }
            for (name, text) in programs { try stage.write(text, to: "programs/\(name)") }
            baseline = try await stage.repository("upstream/m", tags: ["1.0.0"])
            _ = try await stage.repository("checkout", origin: "https://github.com/rule-forks/a-m")
            try state(baseline: baseline)
            try stage.write(#"{"measures": []}"#, to: "comparison.json")
        }

        func state(baseline: Swift.String?) throws {
            let baseline = baseline.map { #", "baseline": "\#($0)""# } ?? ""
            try stage.write(
                #"{"placement": [{"repository": "rule-forks/a-m", "class": "fork", "upstream": "file://\#(stage.root)/upstream/m", "matches": "1.0.0"\#(baseline)}]}"#,
                to: "inventory.json"
            )
        }

        func eval(_ options: Swift.String..., exit code: Swift.Int32 = 0) async throws -> Swift.String {
            let files = ["--inventory", "\(stage.root)/inventory.json", "--comparison", "\(stage.root)/comparison.json", "--output", "\(stage.root)/out.json"]
            return try await stage.run(["fork", "eval", "\(stage.root)/checkout", "--work", "\(stage.root)/work"] + files + options, exit: code).out
        }

        func measures() throws -> Swift.Set<Swift.String> {
            let json = try JSON.parse(stage.text("out.json"))
            return Swift.Set(
                (json["measures"].array ?? []).map {
                    "\(Swift.String($0["suite"])) \(Swift.String($0["metric"])) \(Swift.Int($0["before"]) ?? -1) \(Swift.Int($0["after"]) ?? -1)"
                }
            )
        }
    }
#endif
