#if Command
    import Fleet

    extension Fleet.Application.Break {
        struct Kept: Sendable {
            let copy: Swift.String
            private let listing: Swift.String
        }
    }

    extension Fleet.Application.Break.Kept {
        private static let listed = """
            cd "$1" && find . -name .build -prune -o -path './times*' -o -path './events-*' -o ! -type d -printf '%p %y %s %T@ %l\\n' | LC_ALL=C sort
            """

        init(_ copy: Swift.String) async throws(Fleet::Fleet.Error) {
            _ = try await Self.said("mkdir -p \"$1/.build\" && tar -C \"$1\" --exclude=.build -cf \"$1/.build/kept.tar\" .", copy)
            self.init(copy: copy, listing: try await Self.said(Self.listed, copy))
        }

        func isWhole() async throws(Fleet::Fleet.Error) -> Swift.Bool { try await Self.said(Self.listed, copy) == listing }

        func restore() async throws(Fleet::Fleet.Error) {
            let script = "find \"$1\" -mindepth 1 -maxdepth 1 ! -name .build -exec rm -rf {} + && tar -C \"$1\" -xf \"$1/.build/kept.tar\""
            _ = try await Self.said(script, copy)
        }

        private static func said(_ script: Swift.String, _ copy: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String {
            let run = try await Fleet.Application.Sweep.Lint.run(["bash", "-o", "pipefail", "-c", script, "bash", copy])
            guard run.code == 0 else { throw .filesystem("cannot keep the files of \(copy): \(run.err)") }
            return run.out
        }
    }
#endif
