#if Command
    import Fleet_Command_Test_Support
    import DWARF
    import Object_Code
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Hidden {
        @Suite struct Test {
            typealias Hidden = Fleet.Application.Hidden

            @Test
            func `a source file is named from the last Sources folder on its path`() {
                #expect(Hidden.relative(.init("/w/Sources/kit/Sources/Kit/Kit.swift")) == "Sources/Kit/Kit.swift")
                #expect(Hidden.relative(.init("/w/kit/Kit.swift")) == "/w/kit/Kit.swift")
            }

            #if os(Linux) && arch(x86_64)
                static let swift = """
                    case "$*" in
                      *dump-package*) cat "$ANSWERS/dump";;
                      demangle*) shift; exec "$(dirname "$(command -v swiftc)")/swift-demangle" "$@";;
                    esac
                    """

                static let low = """
                    nonisolated(unsafe) var total = 0
                    @inline(never) public func summed(_ a: Swift.Int) -> Swift.Int { total &+= a; return total }

                    """

                static let kit = """
                    import Low
                    public nonisolated(unsafe) var count = 0
                    @inline(never) public func counted() -> Swift.Int { count &+= 1; return count }
                    @inline(never) public func through() -> Swift.Int { counted() }
                    @inline(never) public func plain(_ a: Swift.Int) -> Swift.Int { a &+ 1 }
                    @inline(never) public func below() -> Swift.Int { Low.summed(1) }

                    """

                private static func stage(kit: Swift.String = kit, isTraced: Swift.Bool = true) async throws -> Fleet.Application.Stage {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("swift", Self.swift)
                    try stage.write(
                        #"{"name": "kit", "dependencies": [], "toolsVersion": {"_version": "6.0.0"}, "targets": "#
                            + #"[{"name": "Kit", "type": "regular", "dependencies": [], "exclude": [], "packageAccess": true, "resources": [], "settings": []}]}"#,
                        to: "answers/dump"
                    )
                    try stage.write("let package = Package(name: \"kit\")", to: "kit/Package.swift")
                    for (package, module, text) in [("low", "Low", Self.low), ("kit", "Kit", kit)] {
                        try stage.write(text, to: "\(package)/Sources/\(module)/\(module).swift")
                        let objects = "\(stage.root)/kit/.build/out/Intermediates.noindex/\(package).build/Release/\(module).build"
                        try Fleet.Application.Compose.make(objects)
                        try Fleet.Application.Compose.make("\(stage.root)/modules")
                        let made = try await Fleet.Application.Sweep.Lint.run([
                            "swiftc", "-O", "-wmo", isTraced ? "-g" : "-gnone", "-parse-as-library", "-swift-version", "6", "-module-name", module, "-I", "\(stage.root)/modules", "-emit-module",
                            "-emit-module-path", "\(stage.root)/modules/\(module).swiftmodule", "-c", "\(stage.root)/\(package)/Sources/\(module)/\(module).swift",
                            "-o", "\(objects)/\(module).o",
                        ])
                        #expect(made.code == 0, "\(made.err)")
                    }
                    return stage
                }

                private static func run(_ stage: Fleet.Application.Stage, _ options: Swift.String..., exit code: Swift.Int32 = 0) async throws -> Fleet.Application.Stage.Ended {
                    try await stage.run(["hidden"] + options, exit: code, in: "kit", environment: ["ANSWERS": "\(stage.root)/answers"])
                }

                @Test(.hang)
                func `a function that reads global state or calls one below that does is counted, and named where the state comes in`() async throws {
                    let stage = try await Self.stage()
                    let ended = try await Self.run(stage, "--lines")
                    #expect(
                        ended.out == """
                            kit: 4 of 5 Swift functions read state they are not given (global 4); 0 unknown; 1 clean
                            count.unsafeMutableAddressor [global]
                                Sources/Kit/Kit.swift:2
                            counted() [global]
                                Sources/Kit/Kit.swift:3
                            below() [global]
                                Sources/Kit/Kit.swift:6

                            """
                    )
                    let short = try await Self.run(stage)
                    #expect(short.out.split(separator: "\n").count == 1)
                    #expect(ended.out.hasPrefix(short.out))
                    let all = try await Self.run(stage, "--all").out.split(separator: "\n")
                    #expect(all.map { $0.prefix { $0 != ":" } } == ["kit", "low"])
                    #expect(all.first.map { "\($0)\n" } == short.out)
                    let moved = try await Fleet.Application.Sweep.Lint.run(["mv", "\(stage.root)/kit/.build", "\(stage.root)/kit/built"])
                    #expect(moved.code == 0)
                    #expect(try await Self.run(stage, "--build", "built").out == short.out)
                }

                @Test(.hang)
                func `a call to outside brings a source in, one of a closure is not seen, and a package without either is clean`() async throws {
                    let source = """
                        import Glibc
                        nonisolated(unsafe) var count = 0
                        @inline(never) public func timed() -> Swift.Int { time(nil) }
                        @inline(never) public func asked(_ value: () -> Swift.Int) -> Swift.Int { value() }
                        @inline(never) public func both(_ value: () -> Swift.Int) -> Swift.Int { count &+= value(); return count }

                        """
                    let mixed = try await Self.run(try await Self.stage(kit: source), "--lines").out
                    #expect(mixed.hasPrefix("kit: 2 of 3 Swift functions read state they are not given ("))
                    #expect(mixed.contains("; 1 unknown; 0 clean\n"))
                    #expect(mixed.contains("timed() [clock]\n    Sources/Kit/Kit.swift:3\n"))
                    #expect(mixed.contains("both(_:) [global]\n    Sources/Kit/Kit.swift:5\n"))
                    let clean = try await Self.stage(kit: "@inline(never) public func plain(_ a: Swift.Int) -> Swift.Int { a &+ 1 }\n")
                    #expect(try await Self.run(clean).out == "kit: 0 of 1 Swift functions read state they are not given; 0 unknown; 1 clean\n")
                }

                @Test(.hang)
                func `without debug lines the entries are in the order of their names, and a name no tool reads stays as it is`() async throws {
                    let stage = try await Self.stage(isTraced: false)
                    try stage.tool("swift", Self.swift.replacing("demangle*)", with: "none*)"))
                    let lines = try await Self.run(stage, "--lines").out.split(separator: "\n").dropFirst()
                    #expect(lines.count == 3)
                    #expect(lines.allSatisfy { $0.hasPrefix("$s3Kit") && $0.hasSuffix(" [global]") })
                    #expect(lines.elementsEqual(lines.sorted()))
                }

                @Test(.hang)
                func `JSON holds the count of the package and then each entry`() async throws {
                    let stage = try await Self.stage()
                    let ended = try await Self.run(stage, "--json")
                    let lines = ended.out.split(separator: "\n")
                    #expect(lines.first?.hasPrefix(#"{"package":"kit","functions":"#) == true)
                    #expect(lines.first?.contains(#""hidden":4,"unknown":0,"clean":1,"#) == true)
                    #expect(lines.count == 4)
                    for source in `Object Code`.Hidden.Source.allCases { #expect(lines.first?.contains("\"\(source)\":") == true) }
                    #expect(lines.dropFirst().allSatisfy { $0.hasPrefix(#"{"function":""#) && $0.contains(#""sources":["global"]"#) && $0.contains(#""lines":["Sources/Kit/Kit.swift:"#) })
                }

                @Test(.hang)
                func `a build without release objects, and one that is no object file, cannot be read`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.write("", to: "kit/Package.swift")
                    let none = try await Self.run(stage, exit: 2)
                    #expect(none.err.contains("rule codes hidden: "))
                    #expect(none.err.contains("no release object files under .build/out/Intermediates.noindex: run swift build -c release first"))
                    try stage.write("no object", to: "kit/.build/out/Intermediates.noindex/kit.build/Release/a.o")
                    #expect(try await Self.run(stage, exit: 2).err.contains("cannot read the object files: "))
                }
            #endif
        }
    }
#endif
