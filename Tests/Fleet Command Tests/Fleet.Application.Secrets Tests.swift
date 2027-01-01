#if Command
    import Fleet_Command_Test_Support
    import Command
    import DWARF
    import Object_Code
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    @Suite struct `Fleet.Application.Secrets Tests` {
        static func finding(_ kind: `Object Code`.Secret.Finding.Kind, line: Swift.UInt64) -> `Object Code`.Secret.Finding {
            .init(kind: kind, function: "inner", address: line, line: .init(file: "/work/kit/Sources/Kit/Kit.swift", line: line, column: 1))
        }

        static let leaking = `Object Code`.Secret.Verdict(
            function: "sign",
            object: "kit.o",
            marks: [nil],
            findings: [finding(.branch, line: 7), finding(.unknown(.call("given")), line: 9), finding(.trap, line: 3), finding(.release, line: 12)],
            escapes: true
        )

        static let origin = Fleet.Application.Secrets.Origin(folder: "Release-linux-x86_64", compiler: "Swift version 6.4.4")

        static let clean = `Object Code`.Secret.Verdict(function: "seal", object: "kit.o", marks: [nil], findings: [], escapes: false)

        @Test func `each step is named with its kind, line and function, and a release is shown`() {
            let lines = Fleet.Application.Secrets.lines("kit", [Self.leaking, Self.clean], from: Self.origin, names: ["sign": "Kit.sign()"], json: false)
            #expect(
                lines == [
                    "kit (Release-linux-x86_64, Swift version 6.4.4): 2 functions take a secret; 1 steps depend on it (branch 1, address 0, time 0); 1 unknown; 1 traps; 1 releases; 1 clean",
                    "Kit.sign() [its result may hold a secret]",
                    "    branch Sources/Kit/Kit.swift:7 in inner",
                    "    release Sources/Kit/Kit.swift:12 in inner",
                    "    trap Sources/Kit/Kit.swift:3 in inner",
                    "    unknown Sources/Kit/Kit.swift:9 in inner: a call outside the build is given a secret: given",
                    "seal",
                ]
            )
        }

        @Test func `--json gives the counts first and then each finding`() {
            let lines = Fleet.Application.Secrets.lines("kit", [Self.leaking], from: Self.origin, names: [:], json: true)
            #expect(lines.count == 5)
            #expect(lines.first?.contains(#""marked":1"#) == true)
            #expect(lines.first?.contains(#""leaks":1"#) == true)
            #expect(lines.first?.contains(#""build":"Release-linux-x86_64","compiler":"Swift version 6.4.4""#) == true)
            #expect(lines.last?.contains(#""kind":"unknown""#) == true)
        }

        @Test func `a build folder of any platform is found, a debug one is not`() {
            let folders = ["Release", "Release-linux-x86_64", "Release-staticlinux-aarch64", "Debug-linux-x86_64"].map { name in
                Fleet.Application.Secrets.folder(of: "/kit/.build/out/Intermediates.noindex/kit.build/\(name)/Kit.build/a.o")
            }
            #expect(folders == ["Release", "Release-linux-x86_64", "Release-staticlinux-aarch64", nil])
        }

        @Test func `the compiler is read from the object file, and an object that names none has none`() {
            let object = [0, 1] + Swift.Array("Swift version 6.4.4 (swift-6.4.4-RELEASE)".utf8) + [0, 65]
            #expect(Fleet.Application.Secrets.compiler(in: object) == "Swift version 6.4.4 (swift-6.4.4-RELEASE)")
            #expect(Fleet.Application.Secrets.compiler(in: [1, 2, 3]) == nil)
            #expect(Fleet.Application.Secrets.Origin(folder: "Release", compiler: nil).name == "a compiler its object files do not name")
        }

        @Test func `a package without a mark has a line of zeroes`() {
            #expect(Fleet.Application.Secrets.lines("kit", [], from: Self.origin, names: [:], json: false).count == 1)
        }

        @Test func `secrets takes --build, --all and --json`() throws {
            let command = try Command.parse(Fleet.Application.Secrets.self, from: ["--build", "out", "--all", "--json"], initial: .init())
            #expect(command.build == "out")
            #expect(command.all)
            #expect(command.json)
        }

        @Test func `only a call outside the build names a symbol`() {
            #expect(Fleet.Application.Secrets.Entry.symbols(.unknown(.call("given"))) == ["given"])
            #expect(Fleet.Application.Secrets.Entry.symbols(.unknown(.indirect)).isEmpty)
        }

        @Test func `each kind of step and each reason that it is unknown has its own words`() {
            let kinds: [`Object Code`.Secret.Finding.Kind] = [
                .address, .time, .unknown(.indirect), .unknown(.pointer), .unknown(.extent), .unknown(.instruction), .unknown(.depth), .unknown(.size), .unknown(.call("given")),
            ]
            let findings = kinds.map { `Object Code`.Secret.Finding(kind: $0, function: "inner", address: 1, line: nil) }
            let verdict = `Object Code`.Secret.Verdict(function: "f", object: "kit.o", marks: [nil], findings: findings, escapes: false)
            let lines = Fleet.Application.Secrets.lines("kit", [verdict], from: Self.origin, names: ["inner": "Kit.inner()", "given": "Kit.given()"], json: false)
            #expect(
                lines.first == "kit (Release-linux-x86_64, Swift version 6.4.4): 1 functions take a secret; 2 steps depend on it (branch 0, address 1, time 1); 7 unknown; 0 traps; 0 releases; 0 clean"
            )
            #expect(
                lines.dropFirst(2) == [
                    "    address (no line) in Kit.inner()", "    time (no line) in Kit.inner()",
                    "    unknown (no line) in Kit.inner(): a call outside the build is given a secret: Kit.given()",
                    "    unknown (no line) in Kit.inner(): a call through a pointer is given a secret",
                    "    unknown (no line) in Kit.inner(): a pointer with too many or no known origins, while memory holds a secret",
                    "    unknown (no line) in Kit.inner(): a secret is written to the stack without a visible bound",
                    "    unknown (no line) in Kit.inner(): an instruction that is not known is given a secret",
                    "    unknown (no line) in Kit.inner(): following it holds more than the check keeps, so the check stops here and is not finished",
                    "    unknown (no line) in Kit.inner(): the calls go deeper than is followed",
                ]
            )
        }

        @Test func `the help says what the check does not see`() {
            let help = Fleet.Application.Secrets.configuration.discussion
            for word in ["speculative execution", "power", "a compiler of another version"] { #expect(help.contains(word)) }
        }

        #if !os(Windows)
            static let source = """
                #ifdef __APPLE__
                #define SECTION ".pushsection __DWARF,__rule_secret,regular,debug\\n"
                #else
                #define SECTION ".pushsection .rule.secret,\\"e\\"\\n"
                #endif
                #ifdef __x86_64__
                #define RECORD "771:\\n" SECTION ".quad 771b\\n.asciz \\"mark-word %0\\"\\n.popsection"
                #else
                #define RECORD "771:\\n" SECTION ".quad 771b\\n.asciz \\"mark-word %x0\\"\\n.popsection"
                #endif
                volatile unsigned long sink;
                unsigned long NAME(unsigned long k, unsigned long a) {
                #ifdef MARKED
                    __asm__ volatile(RECORD : "+r"(k));
                #endif
                #ifdef LEAK
                    if (k & 1) sink = a;
                #endif
                    return a;
                }

                """

            static func compile(
                _ name: Swift.String,
                of package: Swift.String,
                leaks: Swift.Bool,
                marked: Swift.Bool = true,
                built: Swift.String = "Release",
                in stage: Fleet.Application.Stage
            ) async throws {
                try stage.write(source, to: "kit.c")
                let folder = "\(stage.root)/kit/.build/out/Intermediates.noindex/\(package).build/\(built)/Objects"
                try Fleet.Application.Compose.make(folder)
                let ran = try await Fleet.Application.Sweep.Lint.run(
                    ["clang", "-c", "-O1", "-g", "-DNAME=\(name)"] + (leaks ? ["-DLEAK"] : []) + (marked ? ["-DMARKED"] : []) + ["\(stage.root)/kit.c", "-o", "\(folder)/\(name).o"]
                )
                try #require(ran.code == 0, "\(ran.err)")
            }

            @Test(.hang)
            func `the package's marked functions decide the status, and --all adds those of the packages below it`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write(
                    "// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"Kit\", targets: [.target(name: \"Kit\")])\n",
                    to: "kit/Package.swift"
                )
                try stage.write("", to: "kit/Sources/Kit/Kit.swift")
                try await Self.compile("seal", of: "Kit", leaks: false, in: stage)
                try await Self.compile("sign", of: "lower", leaks: true, in: stage)
                let alone = try await stage.run("secrets", in: "kit")
                #expect(
                    alone.out.hasPrefix(
                        "kit (Release, a compiler its object files do not name): 1 functions take a secret; 0 steps depend on it (branch 0, address 0, time 0); 0 unknown; 0 traps; 0 releases; 1 clean\n"
                    )
                )
                #expect(!alone.out.contains("lower"))
                let every = try await stage.run("secrets", "--all", exit: 1, in: "kit")
                #expect(every.out.contains("lower (Release, a compiler its object files do not name): 1 functions take a secret; 1 steps depend on it (branch 1, address 0, time 0)"))
                #expect(every.out.contains("    branch "))
                #expect(every.out.hasPrefix("kit (Release"))
                Fleet.Application.Sweep.remove("\(stage.root)/kit/.build/out/Intermediates.noindex/Kit.build/Release/Objects/seal.o")
                try await Self.compile("open", of: "Kit", leaks: false, marked: false, in: stage)
                #expect(
                    try await stage.run("secrets", in: "kit").out
                        == "\(try #require(Fleet.Application.Secrets.lines("kit", [], from: .init(folder: "Release", compiler: nil), names: [:], json: false).first))\n"
                )
            }

            @Test(.hang)
            func `each release build folder of the package is reported, and a run of its tests reads their marked functions`() async throws {
                let stage = try Fleet.Application.Stage()
                try stage.write(
                    "// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"Kit\", targets: [.target(name: \"Kit\")])\n",
                    to: "kit/Package.swift"
                )
                try stage.write("", to: "kit/Sources/Kit/Kit.swift")
                try await Self.compile("seal", of: "Kit", leaks: false, in: stage)
                try await Self.compile("open", of: "Kit", leaks: false, built: "Release-linux-x86_64", in: stage)
                let lines = try await stage.run("secrets", in: "kit").out.split(separator: "\n").filter { $0.hasPrefix("kit (") }
                #expect(lines.map { $0.prefix { $0 != "," } } == ["kit (Release", "kit (Release-linux-x86_64"])
                #expect(try await stage.run("secrets", "--run", exit: 2, in: "kit").err.contains("0 test runners under "))
            }

            @Test(.hang)
            func `a package without a release build, or with an object that is none, ends with the status 2`() async throws {
                let stage = try Fleet.Application.Stage()
                #expect(try await stage.run("secrets", exit: 2).err.contains("no release object files under .build/out/Intermediates.noindex: run swift build -c release first"))
                try stage.write("// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: \"Kit\", targets: [.target(name: \"Kit\")])\n", to: "Package.swift")
                try stage.write("", to: "Sources/Kit/Kit.swift")
                try stage.write("no object", to: ".build/out/Intermediates.noindex/Kit.build/Release/a.o")
                #expect(try await stage.run("secrets", exit: 2).err.contains("rule codes secrets: "))
            }
        #endif
    }
#endif
