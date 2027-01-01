#if Command && os(Linux)
    import Source
    import Source_Swift
    import Glibc
    import Fleet
    import Fleet_Counted
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Allocations {
        struct Scene: Swift.Codable, Swift.Sendable {
            let root: Swift.String
        }
    }

    extension Fleet.Application.Allocations.Scene {
        static let manifest = """
            // swift-tools-version: 6.4
            import PackageDescription

            let package = Package(
                name: "kit",
                products: [.library(name: "Kit", targets: ["Kit"])],
                targets: [.target(name: "Kit")]
            )

            """

        static let source = """
            public enum Kit {
                public static func size() -> Int { 0 }
                public static func sum(_ values: [Int]) -> Int { 0 }
                public static func swap(_ value: Kernel.Handle) {}
            }

            """

        static let swift = """
            #!/bin/bash
            root=$(dirname "$(dirname "$0")")
            echo "$*" >> "$root/calls"
            kind=$1
            case " $* " in *" --enable-code-coverage "*) kind=record ;; *" --show-bin-path "*) kind=binaries ;; esac
            [ "$1" = package ] && for word in "$@"; do case $word in resolve | update | edit | unedit | dump-package) kind=$word; break ;; esac; done
            number=$(( $(cat "$root/scripts/$kind.count" 2>/dev/null || echo 0) + 1 ))
            echo "$number" > "$root/scripts/$kind.count"
            tests="$root/kit/.build/allocations/Tests/Kit Allocations"
            script="$root/scripts/$kind-$number"
            [ -f "$script" ] || script="$root/scripts/$kind"
            [ -f "$script" ] || exit 0
            . "$script"

            """

        init(_ files: [Swift.String: Swift.String] = [:]) async throws {
            self.init(root: "/tmp/rule-allocations-scene-\(Swift.UInt.random(in: 0...Swift.UInt.max))")
            for folder in ["bin", "scripts", "kit"] { try Fleet.Application.Allocations.create("\(root)/\(folder)") }
            try write(["Package.swift": Self.manifest, "Sources/Kit/Kit.swift": Self.source].merging(files) { $1 })
            try Fleet.Application.Compose.write("[]", at: "\(root)/none.json")
            try await stand(in: "swift", Self.swift)
        }

        var checkout: Swift.String { "\(root)/kit" }

        func remove() { Fleet.Application.Sweep.remove(root) }

        func write(_ files: [Swift.String: Swift.String]) throws {
            for (path, text) in files {
                let file = "\(checkout)/\(path)"
                try Fleet.Application.Allocations.create(Swift.String(file.dropLast(Fleet.Application.Allocations.basename(file).count)))
                try Fleet.Application.Compose.write(text, at: file)
            }
        }

        func stand(in program: Swift.String, _ script: Swift.String) async throws {
            let made = try await Fleet.Application.Sweep.Lint.run(["bash", "-c", "printf %s \"$1\" > \"$0\" && chmod +x \"$0\"", "\(root)/bin/\(program)", script])
            #expect(made.code == 0, "\(made.err)")
        }

        func answer(_ scripts: [Swift.String: Swift.String]) throws {
            for (name, script) in scripts { try Fleet.Application.Compose.write(script + "\n", at: "\(root)/scripts/\(name)") }
        }

        func commit(origin: Swift.String? = nil) async throws {
            let steps =
                [["init", "--quiet", "--initial-branch=main"], ["add", "."]]
                + [["-c", "user.name=test", "-c", "user.email=test@example.com", "commit", "--quiet", "--message=kit"]]
                + (origin.map { [["remote", "add", "origin", $0]] } ?? [])
            for step in steps {
                let run = try await Fleet.Application.Sweep.Lint.run(["git", "-C", checkout] + step)
                #expect(run.code == 0, "\(step): \(run.err)")
            }
        }

        func enter() throws {
            let path = unsafe getenv("PATH").map { unsafe Swift.String(cString: $0) } ?? "/usr/bin:/bin"
            try #require(unsafe chdir(checkout) == 0 && setenv("PATH", "\(root)/bin:\(path)", 1) == 0)
        }

        var calls: [Swift.String] {
            (Fleet.CI.Command.text(atPath: "\(root)/calls") ?? "").split(separator: "\n").map(Swift.String.init)
        }

        func tests(growing: Swift.Bool = false) throws -> [Swift.String: Swift.String] {
            let countings = try Fleet.Application.Allocations(count: true, path: checkout).gathered().countings
            let calls = countings.flatMap { growing ? $0.plan.growth.map { ($0.declaration, $0.test) } : $0.plan.calls.map { ($0.declaration, $0.test) } }
            return Swift.Dictionary(calls) { first, _ in first }
        }
    }

    extension Fleet.Application.Allocations.Scene {
        static func counted(_ name: Swift.String, _ count: Swift.Int, expected: Swift.Int = 0) -> Swift.String {
            Self.printed(["counted", name, "\(count)", "\(expected)", "Kit"])
        }

        static func grown(_ name: Swift.String, _ amounts: [(size: Swift.Int, calls: Swift.Int, bytes: Swift.Int)]) -> Swift.String {
            amounts.map { Self.printed(["grown", name, "\($0.size)", "\($0.calls)", "\($0.bytes)", "Kit"]) }.joined(separator: "\n")
        }

        static func started(_ test: Swift.String) -> Swift.String { Self.printed(["Test \"\(test)\" started."]) }

        static func printed(_ fields: [Swift.String]) -> Swift.String {
            let text = fields.joined(separator: "\t").replacing("'", with: #"'\''"#)
            return "printf '%s\\n' '\(text)'"
        }

        static func refused(at text: Swift.String, _ message: Swift.String) -> Swift.String {
            let text = text.replacing("'", with: #"'\''"#)
            let message = message.replacing("'", with: #"'\''"#)
            return """
                line=$(grep -nF -- '\(text)' "$tests/Kit Allocations.swift" | head -1 | cut -d: -f1)
                printf '%s:%s:9: error: %s\\n' "$tests/Kit Allocations.swift" "$line" '\(message)'
                """
        }
    }
#endif
