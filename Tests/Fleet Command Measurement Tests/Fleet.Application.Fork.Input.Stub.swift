#if Command && !os(Windows)
    import Fleet_Command_Test_Support
    import Process
    import Fleet
    import Fleet_Fork

    @testable import Fleet_Command

    extension Fleet.Application.Fork.Input {
        struct Stub: Swift.Sendable {
            let stage: Fleet.Application.Stage
        }
    }

    extension Fleet.Application.Fork.Input.Stub {
        typealias Side = Fleet.Application.Fork.Input.Side

        init(_ body: Swift.String) throws {
            stage = try .init()
            try stage.write(Self.program(body), to: "Same.sh")
            let folder = try Fleet.Application.Compose.path(stage.root)
            _ = try Process.Spawn.run(.init(executable: "/bin/sh", arguments: ["-c", Fleet.Application.Stage.install], directory: folder))
        }

        func side(
            _ name: Swift.String,
            causes: [Swift.String] = [],
            more variables: [Swift.String] = [],
            seconds: Swift.Double = 600
        ) -> Side {
            .init(
                program: "\(stage.root)/Same",
                kept: "\(stage.root)/kept-\(name)",
                seed: 7,
                operations: ["first", "second"],
                causes: causes,
                frameworks: ["SIDE=\(name)", "CALLS=\(stage.root)/calls-\(name)"] + variables,
                end: .now + .seconds(seconds)
            )
        }

        func calls(_ name: Swift.String) throws -> [Swift.String] {
            try stage.text("calls-\(name)").split(separator: "\n").map(Swift.String.init)
        }

        static func program(_ body: Swift.String) -> Swift.String {
            """
            #!/bin/sh
            [ -z "$CALLS" ] || echo "$*" >> "$CALLS"
            skip=0 from=0 count=0 keep= cases= show= whole=
            while [ $# -gt 0 ]; do
              case $1 in
                --names) printf 'operation\\tfirst\\noperation\\tsecond\\ncause\\tx\\ncause\\ty\\n'; exit 0;;
                --show) show=1;;
                --skip) shift; skip=$1;;
                --from) shift; from=$1; whole=1;;
                --count) shift; count=$1;;
                --keep) shift; keep=$1;;
                --cases) shift; cases=$1;;
              esac
              shift
            done
            say() {
              if [ -n "$keep" ]; then printf '%s\\t%s\\t%s\\t%s\\n' "$n" "$1" "$2" "$3" >> "$keep"; fi
              if [ -n "$show" ]; then printf '%s\\t%s\\t%s\\t%s\\n' "$n" "$1" "$2" "$3"; else printf '%s\\t%s\\t#%s\\t%s\\n' "$n" "$1" "$2" "$3"; fi
            }
            first() { say gives "$n"; }
            second() { say gives "twice $n"; }
            shown() { printf '%s\\tinput\\tnumber %s\\t\\n' "$n" "$n"; }
            is() { [ "$SIDE" = fork ] && [ "$n" = "$1" ]; }
            without() { case ".$without." in *".$1."*) return 0;; esac; return 1; }
            \(body)
            each() {
              [ -z "$show" ] || shown
              [ "$skip" -ge 1 ] || first
              [ "$skip" -ge 2 ] || second
              skip=0
            }
            without=
            last=$((from + count))
            n=$from
            while [ "$n" -lt "$last" ]; do each; n=$((n + 1)); done
            IFS=,
            for asked in $cases; do n=${asked%%:*}; without=${asked#*:}; each; done
            echo end
            """
        }
    }
#endif
