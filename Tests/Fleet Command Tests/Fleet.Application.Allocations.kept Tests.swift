#if Command && os(Linux)
    import Source
    import Source_Swift
    import Fleet
    import Fleet_Counted
    import Benchmark_Suite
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
        func `a part is taken at another commit of the same content, as each sweep commits the release form anew`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            let lines = try await Counted.run(.init(parts: 1), in: scene, exits: 1).lines
            let builds = Self.builds(scene)
            let again = try await Fleet.Application.Sweep.Lint.run([
                "git", "-C", scene.checkout, "-c", "user.name=test", "-c", "user.email=test@example.com", "commit", "--quiet", "--amend", "--message=again",
            ])
            #expect(again.code == 0, "\(again.err)")
            #expect(try await Counted.run(.init(parts: 1), in: scene, exits: 1).lines.dropLast() == lines.dropLast())
            #expect(Self.builds(scene) == builds)
        }

        @Test
        func `a count in parts whose packages do not resolve ends without a part, and says why`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            let failing = "echo 'error: no such package'; exit 1"
            try scene.answer(["resolve": failing, "update": failing])
            let (lines, said) = try await Counted.run(.init(parts: 1), in: scene, exits: 2)
            #expect(said.contains("no such package"), "\(said)")
            #expect(lines.last?.hasPrefix("notrun: the scratch package does not build or run") == true, "\(lines)")
            #expect(Self.builds(scene) == 0)
        }

        static func forked() async throws -> Scene {
            let scene = try await Self.scene()
            let tests = try scene.tests()
            let counted = Scene.counted(try #require(tests["Kit.size()"]), 1).replacing("\t1\t0\tKit'", with: "\t'\"$count\"'\t0\tKit'")
            try scene.answer([
                "test": """
                case "$PWD $*" in *comparisons*) all="$root/kit/.build/comparisons"; count=$(cat "$root/count-original") ;; *) all="$root/kit/.build/allocations"; count=$(cat "$root/count-forked") ;; esac
                if grep -q '"Kit Allocations"' "$all/Package.swift"; then
                \(counted)
                fi
                """,
                "build": #"case "$PWD $*" in *comparisons*) [ -e "$root/stops" ] && { echo 'error: out of memory'; exit 1; } ;; esac; exit 0"#,
            ])
            for file in ["count-original", "count-forked"] { try Fleet.Application.Compose.write("1", at: "\(scene.root)/\(file)") }
            _ = try await Counted.original(of: scene) { #", "baseline": "\#($0)""# }
            return scene
        }

        static func baseline(in scene: Scene) throws -> Swift.String {
            let folder = "\(scene.root)/baselines"
            let name = try #require(try Fleet.Application.Sweep.Graph.entries(of: folder).first { $0.hasSuffix(".json") })
            return try #require(Fleet.CI.Command.text(atPath: "\(folder)/\(name)"))
        }

        @Test(arguments: [false, true])
        func `a call over its original is counted apart in the original, built then where its counts were kept`(isStopped: Swift.Bool) async throws {
            let scene = try await Self.forked()
            defer { scene.remove() }
            let stated = Fleet.Application.Allocations.Stated(inventory: "\(scene.root)/inventory.json", baselines: "\(scene.root)/baselines")
            _ = try await Counted.run(stated, in: scene, exits: 1)
            let kept = try Self.baseline(in: scene)
            try Fleet.Application.Compose.write("2", at: "\(scene.root)/count-forked")
            if isStopped { try Fleet.Application.Compose.write("", at: "\(scene.root)/stops") }
            let builds = Self.builds(scene)
            let (lines, said) = try await Counted.run(stated, in: scene, exits: 1)
            #expect(lines.contains("    over\tKit.size()\t2\t1\toriginal 1"), "\(lines) \(said)")
            #expect(Self.builds(scene) == builds + 2)
            #expect(said.contains("does not build or run here") == isStopped, "\(said)")
            #expect((try Self.baseline(in: scene) == kept) == isStopped)
        }

        @Test
        func `a fork's line shows the count the inventory states in place of the original's`() async throws {
            let scene = try await Self.scene()
            defer { scene.remove() }
            let stated = #"{"what": ["Kit.Kit.size()"], "reason": "on purpose", "detail": "7 against 0: held ready.", "kind": "allocates"}"#
            _ = try await Counted.original(of: scene) { #", "baseline": "\#($0)", "excludes": [\#(stated)]"# }
            let (lines, said) = try await Counted.run(.init(inventory: "\(scene.root)/inventory.json"), in: scene, exits: 1)
            #expect(lines.contains("    held\tKit.size()\t1\t7\toriginal 1"), "\(lines) \(said)")
        }

        @Test
        func `a call of two sizes that grows with their product is named under the growth`() async throws {
            let scene = try await Scene(["Sources/Kit/Kit.swift": "public enum Kit { public static func pair(_ a: [Int], _ b: [Int]) -> Int { 0 } }\n"])
            defer { scene.remove() }
            let plan = try #require(try Fleet.Application.Allocations(count: true, path: scene.checkout).gathered().countings.first).plan
            let printed =
                plan.calls.map { Scene.counted($0.test, 0) }
                + plan.growth.map { Scene.grown($0.test, [(1024, 1, 1), (2048, $0.input == nil ? 100 : 2, 2)]) }
            try scene.answer(["test": printed.joined(separator: "\n")])
            try await scene.stand(in: "valgrind", "#!/bin/bash\nexit 1\n")
            let (lines, said) = try await Counted.run(.init(), in: scene, exits: 0)
            #expect(lines.contains("    grows with a product of sizes\tKit.pair(_:_:)"), "\(lines) \(said)")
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

        @Test(arguments: [
            ("baseline", #""cut""#), ("results", "[{}]"), ("missing", "[{}]"), ("failures", "[{}]"), ("growth", "[{}]"),
            ("growth", #"[{"call":"a","alone":[{},{}]}]"#), ("growth", #"[{"call":"a","alone":[[1,2],[1,2]]}]"#), ("unsized", "[{}]"),
        ])
        func `what is kept with a row that lacks a part is not read`(field: Swift.String, value: Swift.String) {
            typealias Part = Fleet.Application.Allocations.Part
            let counting = Fleet.Application.Allocations.Counting(
                library: .init(product: "Kit", target: "Kit", path: "Sources/Kit"),
                declarations: [],
                types: .init(),
                written: [],
                recorded: []
            )
            func text(_ stated: Swift.String, _ value: Swift.String) -> Swift.String {
                let lists = ["results", "missing", "failures", "growth", "unsized"]
                let fields = (lists.contains(stated) ? lists : lists + [stated]).map { #""\#($0)":\#($0 == stated ? value : "[]")"# }
                return #"{"key":"k","absent":0,"# + fields.joined(separator: ",") + "}"
            }
            #expect(Part(kept: text("results", "[]"), as: "k", of: counting) != nil)
            #expect(Part(kept: text(field, value), as: "k", of: counting) == nil)
        }
    }
#endif
