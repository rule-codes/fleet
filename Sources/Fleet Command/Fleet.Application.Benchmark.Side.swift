#if Command
    import Fleet

    extension Fleet.Application.Benchmark {
        struct Side {
            let root: Swift.String
            let filter: Swift.String
        }
    }

    extension Fleet.Application.Benchmark.Side {
        private static let settings = ["-c", "release", "--enable-all-traits", "-Xswiftc", "-enable-testing"]

        func extract(_ commit: Swift.String) async throws(Fleet::Fleet.Error) {
            let root = Fleet.Application.Conformances.quoted(root)
            let script =
                "set -e; mkdir -p \(root); find \(root) -mindepth 1 -maxdepth 1 ! -name .build -exec rm -rf {} +; "
                + "git archive --output \(root)/.archive.tar \(Fleet.Application.Conformances.quoted(commit)); tar -C \(root) -xf \(root)/.archive.tar; rm \(root)/.archive.tar"
            let result = try await Fleet.Application.Sweep.Lint.run(["sh", "-c", script])
            guard result.code == 0 else { throw .process("cannot write out \(commit): \(Fleet.Application.Conformances.tail(result.err))") }
        }

        func build() async throws(Fleet::Fleet.Error) {
            let result = try await Fleet.Application.Sweep.Lint.run(["swift", "build", "--build-tests", "--package-path", root] + Self.settings)
            guard result.code == 0 else { throw .process("the tests in \(root) do not build: \(Fleet.Application.Conformances.tail(result.err + result.out))") }
        }

        func run() async throws(Fleet::Fleet.Error) -> [Swift.String: Swift.Double] {
            let result = try await Fleet.Application.Sweep.Lint.run(
                ["swift", "test", "--skip-build", "--no-parallel", "--filter", filter, "--package-path", root] + Self.settings
            )
            let output = result.out + "\n" + result.err
            if result.code != 0, output.contains("No matching test cases") || output.contains("no tests found") { return [:] }
            guard result.code == 0 else { throw .process("the benchmarks in \(root) do not pass: \(Fleet.Application.Conformances.tail(output))") }
            return Fleet.Application.Benchmark.Runs.measured(in: output)
        }
    }
#endif
