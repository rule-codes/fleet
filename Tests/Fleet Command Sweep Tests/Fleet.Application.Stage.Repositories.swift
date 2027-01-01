#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import JSON
    import Fleet
    import NIST_FIPS_180
    import Fleet_Composition
    import Fleet_Shader
    import Sweep
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Stage {
        struct Repositories {
            let stage: Fleet.Application.Stage
            var members: [Swift.String] = []
            var heads: [Swift.String] = []
            var nodes: [Swift.String] = []

            init() throws {
                stage = try .init()
                try stage.tool("swift", Self.answering)
                try stage.tool("xcodebuild", Self.answering)
                try stage.tool("curl", "exit 0")
            }
        }
    }

    extension Fleet.Application.Stage.Repositories {
        static let tested = "let package = Package(name: \"p\", targets: [.testTarget(name: \"P Tests\")])\n"

        static let passed = "echo '✔ Test run with 3 tests in 1 suite passed after 0.1 seconds.'"

        private static let answering = """
            here=${PWD##*/fleet/}
            [ "$here" = "$PWD" ] && here=.
            case "$*" in
                --version) cat "${TMPDIR}/answers/version" 2> /dev/null || echo 'Swift version 6.4 (test)'; exit 0 ;;
                -print-target-info) verb=info ;;
                "package compute-checksum"*) [ -e "${TMPDIR}/answers/checksum" ] && . "${TMPDIR}/answers/checksum"; echo \(Fleet::Fleet.Shader.checksum.hex); exit 0 ;;
                "sdk install"*) case "$3" in https:*) exit 134 ;; esac; verb=sdk ;;
                *dump-package*) verb=dump ;;
                "package resolve"*) verb=resolve ;;
                -list*) verb=list ;;
                *--product*) verb=product ;;
                *generic/platform=*) verb="$*"; verb=${verb#*generic/platform=}; verb=${verb%% *} ;;
                *) verb=$1 ;;
            esac
            scratch=; xunit=; events=; last=
            for word; do
                case "$last" in
                    --scratch-path) scratch=$word ;;
                    --xunit-output) xunit=$word ;;
                    --event-stream-output-path) events=$word ;;
                esac
                last=$word
            done
            answers=${TMPDIR}/answers/$here
            mkdir -p "$answers"
            number=$(($(cat "$answers/.$verb" 2> /dev/null || echo 0) + 1))
            echo "$number" > "$answers/.$verb"
            if [ -e "$answers/$verb-$number" ]; then . "$answers/$verb-$number"; elif [ -e "$answers/$verb" ]; then . "$answers/$verb"; fi
            """

        func release() throws {
            let release = Fleet::Fleet.Shader.release
            try stage.write("Swift version \(release) (swift-\(release)-RELEASE)\n", to: "answers/version")
        }

        mutating func add(
            _ name: Swift.String,
            manifest: Swift.String = Self.tested,
            owner: Swift.String = Fleet.organization,
            node: Swift.String = "",
            answers: [Swift.String: Swift.String] = [:],
            files: [Swift.String: Swift.String] = ["Sources/P/P.swift": "public let p = 1\n"]
        ) async throws {
            try stage.write(manifest, to: "work/fleet/\(name)/Package.swift")
            for (file, text) in files { try stage.write(text, to: "work/fleet/\(name)/\(file)") }
            for (verb, answer) in answers { try stage.write(answer + "\n", to: "answers/\(name)/\(verb)") }
            let sha = try await stage.repository("work/fleet/\(name)")
            state(name, sha: sha, owner: owner, node: node)
        }

        mutating func state(_ name: Swift.String, sha: Swift.String, owner: Swift.String = Fleet.organization, node: Swift.String = "") {
            members.append(name)
            heads.append(#"{"name": "\#(name)", "owner": "\#(owner)", "sha": "\#(sha)"}"#)
            nodes.append(#"{"name": "\#(name)", "sha": "\#(sha)"\#(node.isEmpty ? "" : ", \(node)")}"#)
        }

        func sweep(
            _ platform: Swift.String,
            _ options: Swift.String...,
            also named: [Swift.String] = [],
            exit code: Swift.Int32 = 0
        ) async throws -> Fleet.Application.Stage.Ended {
            let names = (members + named).map { "\"\($0)\"" }.joined(separator: ", ")
            try stage.write("[\(heads.joined(separator: ",\n"))]\n", to: "work/heads.json")
            try stage.write("[\(nodes.joined(separator: ",\n"))]\n", to: "work/graph.json")
            try stage.write(#"{"parts": [{"id": "g", "tested": [\#(names)], "members": [\#(names)], "files": 1}]}"#, to: "work/plan.json")
            return try await stage.run(["sweep", "package", platform, "g", "--work", "\(stage.root)/work"] + options, exit: code)
        }

        func results(_ folder: Swift.String = "") throws -> [Swift.String: Sweep::Sweep.Result] {
            var results: [Swift.String: Sweep::Sweep.Result] = [:]
            for line in try Fleet.Application.Sweep.lines("\(stage.root)/work/\(folder)results-g.jsonl") {
                let result = try Sweep::Sweep.Result(json: line)
                #expect(results[result.name] == nil, "\(result.name) has one result")
                results[result.name] = result
            }
            return results
        }

        func calls(of name: Swift.String, _ verb: Swift.String) throws -> Swift.Int {
            guard try stage.exists("answers/\(name)/.\(verb)") else { return 0 }
            return Swift.Int(try stage.text("answers/\(name)/.\(verb)").filter(\.isNumber)) ?? 0
        }
    }
#endif
