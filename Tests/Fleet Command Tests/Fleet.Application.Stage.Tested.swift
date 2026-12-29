#if Command && !os(Windows)
    import File_System
    import JSON
    import Fleet
    import Fleet_Composition
    import Sweep
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Stage {
        struct Tested {
            let stage: Fleet.Application.Stage
            var members: [Swift.String] = []
            var heads: [Swift.String] = []
            var nodes: [Swift.String] = []
            var listed: [Swift.String] = []
            var modules: [Swift.String] = []

            init(sleep: Swift.String = Self.sleep) throws {
                stage = try .init()
                if !sleep.isEmpty { try stage.write(sleep, to: "bin/sleep.sh") }
                try stage.tool("swift", Self.swift)
                try stage.tool("rule", Self.rule)
            }
        }
    }

    extension Fleet.Application.Stage.Tested {
        static let tested = "// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"p\", targets: [.testTarget(name: \"P Tests\")])\n"

        static let untested = "// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"p\")\n"

        static let sleep = "#!/bin/sh\ncase \"$1\" in ?) exec /bin/sleep 0.$1 ;; *) exec /bin/sleep $(($1 / 10)) ;; esac\n"

        static let events = #"""
            put() { printf "$@" >> "$events"; }
            begin() {
                put '{"kind":"test","payload":{"id":"%s/T.swift:1:1","kind":"function","name":"%s"},"version":0}\n' "$1" "${1##*/}"
                put '{"kind":"event","payload":{"instant":{"absolute":1},"kind":"testStarted","testID":"%s/T.swift:1:1"},"version":0}\n' "$1"
                echo "◇ Test ${1##*/} started."
            }
            finish() {
                put '{"kind":"event","payload":{"instant":{"absolute":%s},"kind":"testEnded","testID":"%s/T.swift:1:1"},"version":0}\n' "${2:-1}" "$1"
            }
            close() { put '{"kind":"event","payload":{"instant":{"absolute":9},"kind":"runEnded","messages":[]},"version":0}\n'; }
            pass() {
                for test; do begin "$test"; finish "$test"; echo "✔ Test ${test##*/} passed after 0.1 seconds."; done
            }
            fail() {
                begin "$1"
                put '{"kind":"event","payload":{"instant":{"absolute":1},"issue":{"isKnown":false},"kind":"issueRecorded","messages":[{"symbol":"fail","text":"no"}],"testID":"%s/T.swift:1:1"},"version":0}\n' "$1"
                finish "$1"; echo "✘ Test ${1##*/} failed after 0.1 seconds with 1 issue."
            }
            ran() { echo "✔ Test run with $1 tests in 1 suite passed after 0.1 seconds."; }
            """#

        static let dump = #"""
            dump() {
                PATH=${PATH#*:}; export PATH
                kept="$TMPDIR/dump-$(cat Package*.swift | cksum | tr ' ' -)"
                if [ ! -e "$kept" ]; then
                    swift "$@" > "$kept.$$" || exit 1
                    sed "s|$PWD|@here@|g" "$kept.$$" > "$kept.$$.made"; mv "$kept.$$.made" "$kept"
                fi
                sed "s|@here@|$PWD|g" "$kept"; exit 0
            }
            """#

        private static let swift = """
            \(dump)
            for word; do
                case "$last" in --event-stream-output-path) events=$word ;; --filter) filter=$word ;; --test-product) product=$word ;; esac
                last=$word
            done
            \(events)
            case "$*" in
                --version) echo 'Swift version 6.4 (test)'; exit 0 ;;
                *dump-package*) dump "$@" ;;
                *--list-tests) verb=list ;;
                *)
                    verb=${filter#^(}; verb=${verb%%_Tests*}
                    [ -n "$product" ] && verb="product-${product%-composed}"
                    case "${events##*/events-}" in [0-9]*) ;; *) verb=$verb-alone ;; esac
                    ;;
            esac
            if [ -e "$TMPDIR/answers/$verb" ]; then . "$TMPDIR/answers/$verb"; fi
            """

        private static let rule = """
            names=
            for word; do
                case "$word" in */fleet/*) names="$names ${word##*/}" ;; esac
                case "$last" in --into) into=$word ;; esac
                last=$word
            done
            state() { printf '{"name":"%s","state":"%s","detail":"%s"}\\n' "$1" "$2" "$3" >> "$into/results.jsonl"; }
            mkdir -p "$into/logs"
            cp "$TMPDIR/declared" "$into/tests.jsonl"
            number=$(($(cat "$TMPDIR/answers/.compose" 2> /dev/null || echo 0) + 1))
            mkdir -p "$TMPDIR/answers"; echo "$number" > "$TMPDIR/answers/.compose"
            if [ -e "$TMPDIR/answers/compose-$number" ]; then . "$TMPDIR/answers/compose-$number"; exit 0; fi
            if [ -e "$TMPDIR/answers/compose" ]; then . "$TMPDIR/answers/compose"; exit 0; fi
            for name in $names; do state "$name" green; done
            """

        mutating func add(
            _ name: Swift.String,
            _ tests: [Swift.String] = [],
            manifest: Swift.String = Self.tested,
            files: [Swift.String: Swift.String] = [:],
            node: Swift.String = "",
            head: Swift.String = "",
            chunk: Swift.String = "",
            alone: Swift.String = "",
            runner: Swift.String? = nil
        ) async throws {
            let module = name.prefix(1).uppercased() + name.dropFirst()
            try stage.write(manifest, to: "work/fleet/\(name)/Package.swift")
            for (file, text) in files { try stage.write(text, to: "work/fleet/\(name)/\(file)") }
            if !chunk.isEmpty { try stage.write(chunk + "\n", to: "answers/\(module)") }
            if !alone.isEmpty { try stage.write(alone + "\n", to: "answers/\(module)-alone") }
            if let runner {
                let file = "work/composed/.build/out/Products/debug/\(name)-composed-test-runner"
                try stage.write("#!/bin/sh\n\(runner)\n", to: file)
                try File.System.Metadata.Permissions.set(.executable, at: try Fleet.Application.Compose.path("\(stage.root)/\(file)"))
            }
            state(name, sha: try await stage.repository("work/fleet/\(name)"), node: node, head: head)
            listed += tests
            if !tests.isEmpty { modules.append(#"{"name": "\#(name)", "modules": ["\#(module)_Tests"]}"#) }
        }

        mutating func state(_ name: Swift.String, sha: Swift.String, node: Swift.String = "", head: Swift.String = "") {
            members.append(name)
            heads.append(#"{"name": "\#(name)", "sha": "\#(sha)"\#(head.isEmpty ? "" : ", \(head)")}"#)
            nodes.append(#"{"name": "\#(name)", "sha": "\#(sha)", "files": 1\#(node.isEmpty ? "" : ", \(node)")}"#)
        }

        func lay(tested: [Swift.String]? = nil) throws {
            func quoted(_ names: [Swift.String]) -> Swift.String { names.map { "\"\($0)\"" }.joined(separator: ", ") }
            try stage.write("[\(heads.joined(separator: ",\n"))]\n", to: "work/heads.json")
            try stage.write("[\(nodes.joined(separator: ",\n"))]\n", to: "work/graph.json")
            let part = #"{"id": "p", "tested": [\#(quoted(tested ?? members))], "members": [\#(quoted(members))], "files": 1}"#
            try stage.write(#"{"parts": [\#(part)]}"#, to: "work/plan.json")
            try stage.write(modules.joined(separator: "\n"), to: "declared")
            if try !stage.exists("answers/list") { try stage.write("cat \"$TMPDIR/listed\"\n", to: "answers/list") }
            try stage.write(listed.joined(separator: "\n") + "\n", to: "listed")
        }

        func sweep(
            _ options: Swift.String...,
            platform: Swift.String = "linux",
            tested: [Swift.String]? = nil,
            exit code: Swift.Int32 = 0
        ) async throws -> Fleet.Application.Stage.Ended {
            try lay(tested: tested)
            let arguments = ["sweep", "part", "p", "--work", "\(stage.root)/work", "--rule", "\(stage.root)/bin/rule", "--platform", platform]
            return try await stage.run(arguments + options, exit: code)
        }

        func go(deadline: Swift.Int, least: Swift.Int, silence: Swift.Int = 900) async throws -> Swift.String {
            try lay()
            let result = await #expect(processExitsWith: .success, observing: [\.standardOutputContent]) {
                [
                    root = stage.root as Swift.String, deadline = deadline as Swift.Int, least = least as Swift.Int,
                    silence = silence as Swift.Int
                ] in
                try Fleet.Application.Stage.enter(root)
                var run = try Fleet.Application.Sweep.Part.Run(
                    .init(part: "p", work: "\(root)/work", rule: "\(root)/bin/rule", platform: "linux", deadline: deadline, single: 0, silence: silence)
                )
                run.least = least
                run.now = Self.clock(from: run.started, spent: "\(root)/spent")
                try await run.go()
            }
            return Swift.String(decoding: try #require(result).standardOutputContent, as: Swift.UTF8.self)
        }

        static func clock(from start: Swift.ContinuousClock.Instant, spent file: Swift.String) -> @Sendable () -> Swift.ContinuousClock.Instant {
            { start + .seconds(Fleet.Application.Fork.Surface.text(file).flatMap { Swift.Int($0.filter(\.isNumber)) } ?? 0) }
        }

        func results(_ file: Swift.String = "results-p.jsonl") throws -> [Swift.String: Sweep::Sweep.Result] {
            var results: [Swift.String: Sweep::Sweep.Result] = [:]
            for line in try Fleet.Application.Sweep.lines("\(stage.root)/work/\(file)") {
                let result = try Sweep::Sweep.Result(json: line)
                #expect(results[result.name] == nil, "\(result.name) has one result")
                results[result.name] = result
            }
            return results
        }

        func said(_ name: Swift.String) throws -> Swift.String { try results()[name].map { "\($0.state.rawValue): \($0.detail)" } ?? "none" }

        func calls(_ name: Swift.String, containing word: Swift.String = "") throws -> [Swift.String] {
            try stage.calls.filter { $0.hasPrefix("\(name) ") && $0.contains(word) }
        }
    }
#endif
