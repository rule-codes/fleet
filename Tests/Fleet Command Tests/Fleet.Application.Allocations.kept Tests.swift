#if Command && os(Linux)
    import Fleet
    import Fleet_Counted
    import Git
    import Standard_Library_Extensions_Test_Support
    import Tagged
    import Testing

    @testable import Fleet_Command

    @Suite(.hang)
    struct `Fleet.Application.Allocations.kept Tests` {
        typealias Scene = Fleet.Application.Allocations.Scene
        typealias Counted = `Fleet.Application.Allocations+counted Tests`

        static let manifest = """
            // swift-tools-version: 6.4
            import PackageDescription

            let package = Package(
                name: "kit",
                products: [.library(name: "Kit", targets: ["Kit"]), .library(name: "Low", targets: ["Low"]), .library(name: "Bare", targets: ["Bare"])],
                targets: [.target(name: "Kit"), .target(name: "Low"), .target(name: "Bare")]
            )

            """

        static func scene() async throws -> Scene {
            let scene = try await Scene([
                "Package.swift": Self.manifest,
                ".gitignore": ".build/\n",
                "Sources/Low/Low.swift": "public enum Low {\n    public static func depth() -> Int { 0 }\n    public static func swap(_ value: Kernel.Handle) {}\n}\n",
                "Sources/Bare/Bare.swift": "public enum Bare {\n    public static func swap(_ value: Kernel.Handle) {}\n}\n",
            ])
            let tests = try scene.tests()
            let growing = try scene.tests(growing: true)
            let kit = [
                Scene.counted(try #require(tests["Kit.size()"]), 1), Scene.counted(try #require(tests["Kit.sum(_:)"]), 0),
                Scene.grown(try #require(growing["Kit.sum(_:)"]), [(1024, 1, 100), (2048, 1, 200)]),
            ]
            let low = Scene.counted(try #require(tests["Low.depth()"]), 0).replacing("\tKit'", with: "\tLow'")
            let printed = """
                case "$PWD $*" in *comparisons*) all="$root/kit/.build/comparisons" ;; *) all="$root/kit/.build/allocations" ;; esac
                if grep -q '"Kit Allocations"' "$all/Package.swift"; then
                \(kit.joined(separator: "\n"))
                fi
                if grep -q '"Low Allocations"' "$all/Package.swift"; then
                [ -e "$root/stops" ] && { echo 'error: out of memory'; exit 1; }
                \(low)
                fi
                """
            let pins = #"for dir in allocations comparisons; do [ -d "$root/kit/.build/$dir" ] && echo '{"pins":[]}' > "$root/kit/.build/$dir/Package.resolved"; done; true"#
            try scene.answer(["test": printed, "update": pins])
            try await scene.stand(in: "valgrind", "#!/bin/bash\nexit 1\n")
            try await scene.commit()
            return scene
        }

        static func builds(_ scene: Scene) -> Swift.Int { scene.calls.count { $0.hasPrefix("build ") } }

        @Test(arguments: [false, true])
        func `the parts of a package give the lines and the verdict of one whole run, and a counted part is not counted again`(json: Swift.Bool) async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            let whole = try await Counted.run(.init(json: json), in: scene, exits: 1).lines
            #expect(whole.contains { $0.contains("Kit.size()") } && whole.contains { $0.contains("Low.depth()") } && whole.contains { $0.contains("Bare") })
            let before = Self.builds(scene)
            let parts = try await Counted.run(.init(json: json, parts: 1, jobs: 2), in: scene, exits: 1).lines
            #expect(parts == whole)
            #expect(Self.builds(scene) == before + 2)
            #expect(scene.calls.last { $0.hasPrefix("build ") }?.hasSuffix(" --jobs 2") == true)
            #expect(try await Counted.run(.init(json: json, parts: 1), in: scene, exits: 1).lines == whole)
            #expect(Self.builds(scene) == before + 2)
        }

        @Test
        func `the parts are kept in the folder named to keep them, and taken from there`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            let stated = Fleet.Application.Allocations.Stated(keep: "\(scene.root)/elsewhere", parts: 1)
            let lines = try await Counted.run(stated, in: scene, exits: 1).lines
            #expect(Fleet.CI.Command.text(atPath: "\(scene.root)/elsewhere/Low.json") != nil)
            let builds = Self.builds(scene)
            #expect(try await Counted.run(stated, in: scene, exits: 1).lines == lines)
            #expect(Self.builds(scene) == builds)
        }

        @Test
        func `the parts of a fork give the lines and the verdict of one whole count, and keep the original's counts`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            _ = try await Counted.original(of: scene) { #", "baseline": "\#($0)""# }
            let inventory = "\(scene.root)/inventory.json"
            let whole = try await Counted.run(.init(inventory: inventory, baselines: "\(scene.root)/whole"), in: scene, exits: 1).lines
            #expect(whole.last?.contains("a fork: ") == true, "\(whole)")
            let stated = Fleet.Application.Allocations.Stated(inventory: inventory, baselines: "\(scene.root)/parted", parts: 1)
            let parts = try await Counted.run(stated, in: scene, exits: 1).lines
            #expect(parts == whole)
            let builds = Self.builds(scene)
            #expect(try await Counted.run(stated, in: scene, exits: 1).lines == whole)
            #expect(Self.builds(scene) == builds)
        }

        @Test
        func `named targets are joined with those counted before, and the package is a part until each is counted`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            let whole = try await Counted.run(.init(), in: scene, exits: 1).lines
            let (lines, said) = try await Counted.run(.init(targets: "Low"), in: scene, exits: 2)
            #expect(lines.last?.hasPrefix("part: 1 calls counted, 0 over, 2 public declarations not counted without a recorded reason; 1 targets are left; kit at ") == true, "\(lines)")
            #expect(!lines.contains { $0.contains("Kit.size()") })
            #expect(said.contains("not counted yet at this commit: Kit\n"))
            #expect(try await Counted.run(.init(json: true, targets: "Low"), in: scene, exits: 2).lines.last?.contains(#""state":"part""#) == true)
            #expect(try await Counted.run(.init(targets: "Low, Kit"), in: scene, exits: 1).lines == whole)
            #expect(try await Counted.run(.init(targets: "Lower"), in: scene, exits: 2).said.contains("--targets names no counted target: Lower; the counted targets are Bare, Kit, Low"))
        }

        @Test
        func `a run that was stopped goes on at the target where it stopped`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            let whole = try await Counted.run(.init(), in: scene, exits: 1).lines
            try scene.answer([
                "build":
                    #"grep -q '"Low Allocations"' "$root/kit/.build/allocations/Package.swift" && [ ! -e "$root/room" ] && { echo 'error: out of memory'; exit 1; }; exit 0"#
            ])
            #expect(try await Counted.run(.init(parts: 1), in: scene, exits: 2).lines.last?.hasPrefix("notrun: ") == true)
            let before = Self.builds(scene)
            try Fleet.Application.Compose.write("", at: "\(scene.root)/room")
            #expect(try await Counted.run(.init(parts: 1), in: scene, exits: 1).lines == whole)
            #expect(Self.builds(scene) == before + 1)
        }

        @Test
        func `a part is counted again at another commit or with another hand-written call, and none is kept of uncommitted changes`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            _ = try await Counted.run(.init(parts: 3), in: scene, exits: 1)
            #expect(Self.builds(scene) == 1)
            try scene.write(["Tests/Allocations/Low/Low.swift": "// a call\n"])
            let said = try await Counted.run(.init(parts: 3), in: scene, exits: 1).said
            #expect(said.contains("no part is kept or taken from an earlier run"))
            #expect(Self.builds(scene) == 2)
            try await scene.commit()
            _ = try await Counted.run(.init(targets: "Kit"), in: scene, exits: 2)
            #expect(Self.builds(scene) == 3)
        }

        @Test
        func `what is kept of a target is read back as it was, and a file that is cut off or of another key is not`() throws {
            typealias Part = Fleet.Application.Allocations.Part
            let counting = Fleet.Application.Allocations.Counting(
                library: .init(product: "Kit", target: "Kit", path: "Sources/Kit"),
                declarations: [],
                types: .init(),
                written: [],
                recorded: []
            )
            var part = Part(counting)
            part.results = [
                Fleet.Application.Allocations.Counting.Result(call: "Kit.a()", count: 2, expected: 1, byHand: true, key: "Kit.a()", named: .init(target: "Kit", call: "Kit.a()"), values: "")
            ]
            part.missing = [("Kit.b()", "no", "why"), ("Kit.c()", "no", nil)]
            part.failures = ["it fell"]
            part.absent = 3
            let small = Part.Amounts(size: 1, calls: 2, bytes: 3, instructions: 4)
            let large = Part.Amounts(size: 2, calls: 4, bytes: 6)
            part.growth = [("Kit.d(_:)", small, large, (large, small)), ("Kit.e(_:)", small, large, nil)]
            part.unsized = [("Kit.f(_:)", "too large")]
            let text = part.kept(as: "k")
            let read = try #require(Part(kept: text, as: "k", of: counting))
            #expect(read.kept(as: "k") == text)
            #expect(read.results == part.results && read.absent == 3 && read.growth[0].product?.small == large)
            #expect(Part(kept: text, as: "other", of: counting) == nil)
            #expect(Part(kept: Swift.String(text.dropLast(9)), as: "k", of: counting) == nil)
            #expect(Part(kept: #"{"key":"k"}"#, as: "k", of: counting) == nil)
        }
    }
#endif
