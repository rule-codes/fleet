#if Command
    import Process
    import Synchronization

    enum Printed {
        private struct Key: Hashable {
            let source: Swift.String
            let lower: Swift.String
            let name: Swift.String
        }

        private static let known = Mutex<[Key: Swift.String]>([:])

        static func tree(of source: Swift.String, over lower: Swift.String, named name: Swift.String) throws -> Swift.String {
            let key = Key(source: source, lower: lower, name: name)
            if let printed = known.withLock({ $0[key] }) { return printed }
            let script = #"""
                if [ -z "$SDKROOT" ] && command -v xcrun > /dev/null; then SDKROOT=$(xcrun --show-sdk-path) && export SDKROOT; fi
                frameworks= && if command -v xcrun > /dev/null; then frameworks="$(xcrun --show-sdk-platform-path)/Developer/Library/Frameworks"; fi
                directory=$(mktemp -d) && printf '%s' "$1" > "$directory/t.swift" && printf '%s' "$2" > "$directory/low.swift" &&
                { [ -z "$2" ] || (cd "$directory" && swiftc -emit-module -parse-as-library -module-name low -package-name t low.swift); } &&
                plugins=$(swiftc -print-target-info | sed -n 's/.*"runtimeResourcePath" *: *"\(.*\)".*/\1/p')/host/plugins &&
                swiftc -frontend ${SDKROOT:+-sdk "$SDKROOT"} ${frameworks:+-F "$frameworks"} -plugin-path "$plugins" -plugin-path "$plugins/testing" -dump-ast -dump-ast-format json -module-name "$3" -package-name t -I "$directory" "$directory/t.swift"
                status=$?
                rm -rf "$directory"
                exit $status
                """#
            let output = try Process.Spawn.run(
                .init(
                    executable: try Process.Spawn.Executable.resolve("sh"),
                    arguments: ["-c", script, "sh", source, lower, name],
                    stdout: .pipe,
                    stderr: .pipe
                )
            )
            let printed = Swift.String(decoding: output.stdout ?? [], as: Swift.UTF8.self)
            known.withLock { $0[key] = printed }
            return printed
        }
    }
#endif
