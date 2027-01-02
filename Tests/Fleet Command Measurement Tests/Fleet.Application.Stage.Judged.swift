#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import JSON
    import Fleet
    import Fleet_Fork
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Stage {
        struct Judged {
            let stage: Fleet.Application.Stage
        }
    }

    extension Fleet.Application.Stage.Judged {
        static let manifest = """
            // swift-tools-version: 6.0
            import PackageDescription
            let package = Package(name: "m", targets: [.target(name: "M"), .testTarget(name: "M Tests", dependencies: ["M"])])

            """

        static func traited(_ names: Swift.String...) -> Swift.String {
            let traits = names.map { ".trait(name: \"\($0)\")" }.joined(separator: ", ")
            return manifest.replacing("tools-version: 6.0", with: "tools-version: 6.2").replacing("name: \"m\",", with: "name: \"m\", traits: [\(traits)],")
        }

        static let listed = ["M_Tests.S/a()", "M_Tests.S/b()", "M_Tests.S/c()"]

        static let green = "{\"state\": \"green\", \"unpassed\": []}"

        private static let swift = #"""
            \#(Fleet.Application.Stage.dump)
            for word; do
                case "$last" in
                    --xunit-output) xunit=$word ;;
                    --event-stream-output-path) events=$word ;;
                    --test-product) product=$word ;;
                    --filter) filters="$filters${filters:+
            }$word" ;;
                esac
                [ "$word" = --no-parallel ] && serial=1
                last=$word
            done
            \#(Fleet.Application.Stage.events)
            case "$PWD" in
                */original) side=original ;; */original-build) side=plain ;; */upstream) side=upstream ;; */package) side=fork ;; *) side=checkout ;;
            esac
            case "$PWD" in */traits/*) with=both ;; */trait-*) with=${PWD#*/trait-}; with=${with%%/*} ;; esac
            case "$*" in
                *dump-package*) dump "$@" ;;
                "build --build-tests"*) verb=tests ;; build*) verb=build ;; "test list"*) verb=list ;; *) verb=run ;;
            esac
            answers=$TMPDIR/answers
            mkdir -p "$answers"
            if [ -z "$filters" ]; then
                number=$(($(cat "$answers/.$verb-$side$with" 2> /dev/null || echo 0) + 1))
                echo "$number" > "$answers/.$verb-$side$with"
            fi
            selected() { [ -z "$filters" ] || printf '%s\n' "$1" | grep -qE -e "$filters"; }
            holds() { case "$1" in *"$2"*) return 0 ;; esac; return 1; }
            tests() {
                status=0
                while IFS= read -r test; do
                    selected "$test" || continue
                    if holds "$ending" "$test"; then begin "$test"; echo 'Fatal error: gone'; exit 132; fi
                    if holds "$failing" "$test"; then fail "$test"; status=1; else pass "$test"; fi
                done < "$TMPDIR/listed"
                close
                [ "$status" = 0 ] && ran 1
                exit $status
            }
            if [ -e "$answers/$verb-$side" ]; then . "$answers/$verb-$side"; elif [ -e "$answers/$verb" ]; then . "$answers/$verb"; fi
            case "$verb" in
                list) cat "$TMPDIR/listed" ;;
                run) tests ;;
            esac
            """#

        init(
            _ listed: [Swift.String] = Self.listed,
            original: [Swift.String: Swift.String] = ["Tests/M Tests/T.swift": "import Testing\n"],
            fork: [Swift.String: Swift.String] = ["Tests/M Tests/T.swift": "import Testing\n"],
            excludes: [Swift.String] = [],
            answers: [Swift.String: Swift.String] = [:],
            before: Swift.String? = Self.green
        ) async throws {
            stage = try .init()
            try stage.tool("swift", Self.swift)
            try stage.write(Fleet.Application.Stage.sleep, to: "bin/sleep.sh")
            for (folder, files) in [("m", original), ("checkout", fork)] {
                for (file, text) in ["Package.swift": Self.manifest, "Sources/M/M.swift": "public enum M {}\n"].merging(files, uniquingKeysWith: { $1 }) {
                    try stage.write(text, to: "\(folder)/\(file)")
                }
            }
            _ = try await stage.repository("m", tags: ["1.0.0"])
            _ = try await stage.repository("checkout", origin: "https://github.com/rule-forks/a-m")
            try stage.write(
                #"{"placement": [{"repository": "rule-forks/a-m", "class": "fork", "upstream": "file://\#(stage.root)/m", "matches": "1.0.0", "excludes": [\#(excludes.joined(separator: ", "))]}]}"#,
                to: "inventory.json"
            )
            let builds = before.map { #"{"platform": "\#(Fleet.Application.Compose.platformName)", "before": \#($0)}"# } ?? ""
            try stage.write(#"{"version": "1.0.0", "builds": [\#(builds)]}"#, to: "comparison.json")
            try stage.write(listed.joined(separator: "\n") + "\n", to: "listed")
            for (verb, answer) in answers { try stage.write(answer + "\n", to: "answers/\(verb)") }
        }

        var work: Swift.String { "\(stage.root)/work/rule-forks-a-m" }

        func judge(more: Swift.Int = 0, silence: Swift.Int = 600, limit: Swift.Int = 1200, exit code: Swift.Int32 = 0, sourceLocation: SourceLocation = #_sourceLocation) async throws -> [Swift.String]
        {
            let result = await #expect(processExitsWith: .exitCode(code), observing: [\.standardOutputContent, \.standardErrorContent], sourceLocation: sourceLocation) {
                [root = stage.root as Swift.String, more = more as Swift.Int, silence = silence as Swift.Int, limit = limit as Swift.Int] in
                try await Fleet.Instance.$current.withValue(.tested) {
                    try Fleet.Application.Stage.enter(root)
                    var oracle = Fleet.Application.Fork.Oracle(
                        directories: ["\(root)/checkout"],
                        work: "\(root)/work",
                        output: "\(root)/out.jsonl",
                        inventory: "\(root)/inventory.json",
                        comparison: "\(root)/comparison.json",
                        silence: silence,
                        more: more,
                        limit: .seconds(limit)
                    )
                    try await oracle.run()
                }
            }
            let ended = try #require(result, sourceLocation: sourceLocation)
            let text = Swift.String(decoding: ended.standardOutputContent + ended.standardErrorContent, as: Swift.UTF8.self)
            return text.split(separator: "\n").map(Swift.String.init)
        }

        func gaps() throws -> [Swift.String] {
            try Fleet.Application.Sweep.lines("\(stage.root)/out.jsonl").map { gap in
                "\(Swift.String(gap["kind"])) \(Swift.String(gap["file"]))\(Swift.String(gap["symbol"])): \(Swift.String(gap["message"]))"
            }
        }

        func runs(_ verb: Swift.String) throws -> Swift.Int {
            guard try stage.exists("answers/.\(verb)") else { return 0 }
            return Swift.Int(try stage.text("answers/.\(verb)").filter(\.isNumber)) ?? 0
        }
    }
#endif
