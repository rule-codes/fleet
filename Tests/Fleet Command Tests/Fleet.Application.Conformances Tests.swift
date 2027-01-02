#if Command
    import Fleet_Command_Test_Support
    import Fleet_Reason
    import Source_Identity
    import Source
    import Source_Swift
    import Source_Swift_Conformance
    import Path
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Conformances {
        @Suite(.instance) struct Test {
            @Test func `a conformance probe turns on every trait that the package names`() throws {
                let traits = try Fleet.Application.Conformances.traits(
                    dumped: #"{"traits":[{"name":"default","enabledTraits":[]},{"name":"Serializer"},{"name":"Coder"}]}"#
                )
                #expect(traits == ["Coder", "Serializer"])
                let manifest = Fleet.Application.Conformances.manifest(dependency: "/p/pair", products: ["Pair"], traits: traits)
                #expect(manifest.contains(#".package(path: "/p/pair", traits: ["Coder", "Serializer"]),"#))
                #expect(Fleet.Application.Conformances.manifest(dependency: "/p/pair", products: ["Pair"]).contains(#".package(path: "/p/pair"),"#))
            }

            @Test func `a probe that does not resolve is named by its error, ahead of the progress around it`() throws {
                let log = """
                    Fetching https://github.com/rule-codes/apple from cache
                    Computing version for https://github.com/rule-codes/apple
                    error: Dependencies could not be resolved because no versions of 'ietf' match the requirement 0.1.0..<0.2.0.
                    Computed https://github.com/rule-codes/apple at 0.1.0 (0.00s)
                    """
                let said = Fleet.Application.Conformances.said(log)
                #expect(said == "error: Dependencies could not be resolved because no versions of 'ietf' match the requirement 0.1.0..<0.2.0.")
                let root = "/home/runner/work/.github/.github/work/reportfleet/apple-darwin"
                let failure = Source::Source.Swift.Conformance.Diagnostic(file: try Fleet.Application.Compose.path(root), line: 0, error: true, message: said)
                let line = "rule codes conformances: " + Fleet.Application.Conformances.unbuilt([failure], at: root)
                #expect(line.prefix(300).contains("no versions of 'ietf' match the requirement 0.1.0..<0.2.0"))
            }

            @Test func `a compile error of the probe leads with its message, and its file is named from the package`() throws {
                let failure = Source::Source.Swift.Conformance.Diagnostic(
                    file: try Fleet.Application.Compose.path("/w/pair/Sources/Pair/A.swift"),
                    line: 3,
                    error: true,
                    message: "cannot find 'x' in scope"
                )
                #expect(
                    Fleet.Application.Conformances.unbuilt([failure], at: "/w/pair")
                        == "the package does not build: error: cannot find 'x' in scope (Sources/Pair/A.swift:3)"
                )
            }

            @Test func `output without an error line is told by its last lines`() {
                #expect(Fleet.Application.Conformances.said("one\ntwo\nthree\nfour\nfive\nsix\n") == "two three four five six")
            }

            @Test func `an output's errors are named once, five at most`() {
                let lines = (1...7).map { "/a.swift:\($0):1: error: e\($0)" }
                #expect(Fleet.Application.Conformances.said((lines + lines + ["note"]).joined(separator: "\n")) == lines.prefix(5).joined(separator: " "))
                #expect(Fleet.Application.Conformances.said("a: error: x\nerror: y\n").hasSuffix("error: y"))
            }

            @Test func `a failure outside the package keeps its whole path, and five are told at most`() throws {
                let failures = try (1...6).map { line in
                    Source::Source.Swift.Conformance.Diagnostic(file: try Fleet.Application.Compose.path("/other/A.swift"), line: line, error: true, message: "m\(line)")
                }
                #expect(
                    Fleet.Application.Conformances.unbuilt(failures, at: "/w/pair")
                        == "the package does not build: " + (1...5).map { "error: m\($0) (/other/A.swift:\($0))" }.joined(separator: "; ")
                )
            }

            @Test func `a manifest that evaluates to no JSON is refused, and one without traits has none`() throws {
                #expect(throws: Fleet.Error.self) { try Fleet.Application.Conformances.traits(dumped: "no") }
                #expect(try Fleet.Application.Conformances.traits(dumped: "{}").isEmpty)
            }

            @Test func `the files of the checkouts that name an asked type are read`() throws {
                let folder = "/tmp/rule-conformances-readings-\(Swift.UInt.random(in: 0...Swift.UInt.max))"
                defer { Fleet.Application.Sweep.remove(folder) }
                try Fleet.Application.Allocations.create("\(folder)/kit/Sources/Kit")
                try Fleet.Application.Compose.write("public struct Held {}\n", at: "\(folder)/kit/Sources/Kit/Held.swift")
                try Fleet.Application.Compose.write("public struct Else {}\n", at: "\(folder)/kit/Sources/Kit/Else.swift")
                #expect(try Fleet.Application.Conformances.readings(declaring: ["Kit.Held"], under: folder).count == 1)
                #expect(try Fleet.Application.Conformances.readings(declaring: [], under: folder).isEmpty)
            }

            @Test func `a word for the shell is quoted, its own quotes included`() {
                #expect(Fleet.Application.Conformances.quoted("a b") == "'a b'")
                #expect(Fleet.Application.Conformances.quoted("it's") == #"'it'\''s'"#)
            }

            #if !os(Windows)
                static let swift = #"""
                    verb="$1"; path=.; previous=
                    for word; do [ "$previous" = --package-path ] && path="$word"; previous="$word"; done
                    case "$verb" in
                      package) cat "$ANSWERS/dump"; exit "$(cat "$ANSWERS/evaluated")";;
                      test)
                        cat "$ANSWERS/tested"
                        ! find "$path/Sources" -name '*.swift' -print0 | xargs -0 cat | grep -qF -f "$ANSWERS/untested";;
                      build)
                        if [ -e "$ANSWERS/broken" ]; then cat "$ANSWERS/broken"; exit 1; fi
                        case "$*" in *--enable-all-traits*) traits=all;; *) traits=default;; esac
                        single=; if [ -e "$ANSWERS/single" ]; then case "$path" in *"$(cat "$ANSWERS/single")"*) single=1;; esac; fi
                        probe="$path/Sources/ConformanceProbe/Probe.swift"
                        if grep -q '^typealias ForeignAsked' "$probe" 2>/dev/null; then
                          awk -v known=" $(cat "$ANSWERS/foreign" 2>/dev/null) " '
                            /^typealias ForeignAsked/ { name = $NF; sub(/^.*::`/, "", name); sub(/`$/, "", name)
                              if (!index(known, " " name " ")) print FILENAME ":" FNR ":1: error: cannot find type " name " in scope" }' "$probe" >&2
                          exit 1
                        fi
                        lower=$(sed -n 's/^ *.package(path: "\([^"]*\)".*/\1/p' "$path/Package.swift")
                        if [ -e "$ANSWERS/watched" ]; then ls -i "$lower/$(cat "$ANSWERS/watched")" >> "$ANSWERS/places"; fi
                        find "$path/Sources" ${lower:+"$lower/Sources"} -name '*.swift' | sort | xargs awk -F'\t' -v traits="$traits" -v single="$single" '
                          FILENAME == ARGV[1] { n++; place[n] = $1; code[n] = $2; said[n] = $3; next }
                          single && bad { next }
                          { for (i = 1; i <= n; i++) if (index(traits " " FILENAME, place[i]) && index($0, code[i])) {
                              print (said[i] ~ /^macro / ? said[i] : FILENAME ":" FNR ":5: " said[i])
                              if (said[i] ~ /^(error|fatal)|^macro .*: error: /) { bad = 1; if (single) next } } }
                          END { exit bad }' "$ANSWERS/rules" >&2;;
                    esac
                    """#

                static let kit = """
                    public struct Plain { public let a: Int }
                    public enum Color: Sendable { case red }
                    public struct Held: Sendable { let c: C }
                    public enum Space {}
                    struct Inner { let a: Int }

                    """

                static func refuses(_ conformance: Swift.String, _ type: Swift.String, in place: Swift.String = "probe/") -> Swift.String {
                    "\(place)\task(\(conformance.lowercased()): Kit::\(type).self)\terror: type '\(type)' does not conform to protocol '\(conformance)'"
                }

                private static func stage(
                    _ source: Swift.String = kit,
                    rules: [Swift.String] = [refuses("Equatable", "Plain"), refuses("Hashable", "Plain"), refuses("Sendable", "Held", in: "probe-removed/")],
                    traits: [Swift.String] = [],
                    products: Swift.String = #".library(name: "Kit", targets: ["Kit"])"#
                ) throws -> Fleet.Application.Stage {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("swift", Self.swift)
                    let declared = traits.isEmpty ? "" : "traits: [\(traits.map { ".trait(name: \"\($0)\")" }.joined(separator: ", "))], "
                    try stage.write(#"let package = Package(name: "kit", products: [\#(products)], \#(declared)targets: [.target(name: "Kit")])"#, to: "kit/Package.swift")
                    try stage.write(source, to: "kit/Sources/Kit/Kit.swift")
                    try stage.write(#"{"traits": [\#(traits.map { "{\"name\": \"\($0)\"}" }.joined(separator: ", "))]}"#, to: "answers/dump")
                    try stage.write("0", to: "answers/evaluated")
                    try stage.write("", to: "answers/tested")
                    try stage.write("nothing holds this line\n", to: "answers/untested")
                    try stage.write("[]", to: "none.json")
                    try stage.write(rules.map { $0 + "\n" }.joined(), to: "answers/rules")
                    return stage
                }

                private static func run(_ stage: Fleet.Application.Stage, _ options: Swift.String..., exit code: Swift.Int32) async throws -> Fleet.Application.Stage.Ended {
                    try await stage.run(
                        ["conformances"] + (options.contains("--reasons") ? [] : ["--reasons", "\(stage.root)/none.json"]) + options,
                        exit: code,
                        in: "kit",
                        environment: ["ANSWERS": "\(stage.root)/answers"]
                    )
                }

                @Test(.hang)
                func `a conformance that could be added and one the compiler infers are findings, and nothing is written`() async throws {
                    let stage = try Self.stage()
                    let ended = try await Self.run(stage, exit: 1)
                    let color = Source::Source.Swift.Conformance.Reading(Self.kit, file: "Sources/Kit/Kit.swift").resolved[1].identity
                    #expect(
                        ended.out == """
                            Kit: 3 public structs and enums with a value
                                possible and missing\tPlain\tEquatable
                                possible and missing\tPlain\tHashable
                                declared and inferred\tColor\tSendable\t\(color.name)\t\(color.digest)\tno reason
                            red: 3 types; 2 possible and missing, 1 declared and inferred, 0 not asked (0 not judged), 0 absent on this platform, 0 left out, 0 declared with a reason

                            """
                    )
                    let rows = try await Self.run(stage, "--state", "--repository", "rule-codes/kit", exit: 0).out
                    #expect(rows == #"{"report":"conformance","repository":"rule-codes/kit","path":"\#(color.name)","digest":"\#(color.digest)","verdict":"stands"}"# + "\n")
                    #expect(ended.err.isEmpty)
                    #expect(try stage.text("kit/Sources/Kit/Kit.swift") == Self.kit)
                    #expect(try stage.text("kit/.build/conformances/added-kit/Sources/Kit/Kit.swift").hasSuffix("\nextension Plain: Swift.Equatable {}\nextension Plain: Swift.Hashable {}\n"))
                    #expect(try stage.text("kit/.build/conformances/probe/Package.swift").contains(#".product(name: "Kit", package: "kit"),"#))
                }

                @Test(.hang)
                func `JSON holds one object for each question and the package last`() async throws {
                    let stage = try Self.stage()
                    let ended = try await Self.run(stage, "--json", exit: 1)
                    let lines = ended.out.split(separator: "\n")
                    #expect(lines.count == 10)
                    #expect(lines.first == #"{"target":"Kit","type":"Plain","conformance":"Sendable","state":"inferred","frozen":false,"generic":false}"#)
                    #expect(lines.dropFirst().first == #"{"target":"Kit","type":"Plain","conformance":"Equatable","state":"missing","frozen":false,"generic":false,"finding":"possible and missing"}"#)
                    #expect(
                        lines.contains {
                            $0.hasPrefix(#"{"target":"Kit","type":"Color","conformance":"Sendable","state":"declared","frozen":false,"generic":false,"finding":"declared and inferred","place":"#)
                        }
                    )
                    #expect(
                        lines.last
                            == #"{"package":"kit","state":"red","types":3,"possible and missing":2,"declared and inferred":1,"unknown":0,"not judged":0,"absent":0,"left out":0,"declared with a reason":0}"#
                    )
                }

                @Test(.hang)
                func `with a file named, only the types that file declares are judged`() async throws {
                    let stage = try Self.stage()
                    try stage.write("public struct Whole: Hashable, Sendable { let c: C }\n", to: "kit/Sources/Kit/Whole.swift")
                    let whole = try await Self.run(stage, "--json", "--file", "Sources/Kit/Whole.swift", exit: 1)
                    #expect(whole.out.contains(#""type":"Whole""#))
                    #expect(!whole.out.contains(#""type":"Plain""#))
                    let kit = try await Self.run(stage, "--json", "--file", "Sources/Kit/Kit.swift", exit: 1)
                    #expect(kit.out.contains(#""possible and missing":2,"declared and inferred":1,"#))
                    #expect(!kit.out.contains(#""type":"Whole""#))
                    let none = try await Self.run(stage, "--file", "Sources/Kit/Gone.swift", exit: 0)
                    #expect(none.out.hasPrefix("empty: "))
                }

                @Test(.hang)
                func `the build folder and the reasons are those given, and the probe takes the package's mirrors and versions`() async throws {
                    let stage = try Self.stage("public enum Color: Sendable { case red }\n", rules: [])
                    try stage.write("mirrors", to: "kit/.swiftpm/configuration/mirrors.json")
                    try stage.write("versions", to: "kit/.swiftpm/configuration/versions.json")
                    let place = Source::Source.Swift.Conformance.Reading("public enum Color: Sendable { case red }\n", file: "Sources/Kit/Kit.swift").resolved[0].identity
                    try stage.write(
                        #"[{"place": "\#(place.name)", "digest": "\#(place.digest)", "claim": "toolchain", "reason": "no issue", "writer": 1}]"#,
                        to: "reasons.json"
                    )
                    let ended = try await Self.run(stage, "--build", "\(stage.root)/built", "--reasons", "\(stage.root)/reasons.json", exit: 1)
                    #expect(ended.out.contains("\tits reason names no issue as owner/name#number or its URL\n"))
                    #expect(try stage.text("built/conformances/probe/.swiftpm/configuration/mirrors.json") == "mirrors")
                    #expect(try stage.text("built/conformances/probe/Package.resolved") == "versions")
                    #expect(try !stage.exists("kit/.build"))
                }

                @Test(.hang)
                func `the copies build by the probe's versions, in one build folder for each set of traits, so a dependency is compiled once for each`() async throws {
                    let stage = try Self.stage(traits: ["Extra"])
                    try stage.write("versions", to: "kit/.swiftpm/configuration/versions.json")
                    _ = try await Self.run(stage, exit: 1)
                    let folder = "/kit/.build/conformances"
                    let builds = try stage.calls.filter { $0.hasPrefix("swift build ") }
                    let plain = builds.filter { $0.contains("\(folder)/probe-added-default ") }
                    #expect(!plain.isEmpty && plain.allSatisfy { $0.contains("\(folder)/probe-added-default/.build") && !$0.contains("--enable-all-traits") })
                    let every = builds.filter { !plain.contains($0) }
                    #expect(every.allSatisfy { $0.contains("--scratch-path ") && $0.contains("\(folder)/probe/.build") })
                    #expect(every.filter { $0.contains("\(folder)/probe-added ") }.allSatisfy { $0.contains("--enable-all-traits") })
                    #expect(try stage.text("kit/.build/conformances/added-kit/Package.resolved") == "versions")
                    for path in ["probe", "probe-added", "probe-added-default", "probe-removed"] {
                        #expect(builds.contains { $0.contains("\(folder)/\(path) ") }, "\(path)")
                        #expect(try stage.text("kit/.build/conformances/\(path)/Package.resolved") == "versions", "\(path)")
                    }
                }

                @Test(.hang)
                func `a copy with additions is built as a dependency, and in itself only the targets no library product holds`() async throws {
                    let stage = try Self.stage()
                    try stage.write(
                        #"""
                        {"traits": [], "products": [{"name": "Kit", "targets": ["Kit"], "type": {"library": ["automatic"]}}], "targets": [
                            {"name": "Kit", "type": "regular", "dependencies": [{"byName": ["Held", null]}]},
                            {"name": "Held", "type": "regular", "dependencies": []},
                            {"name": "Narrow", "type": "regular", "dependencies": []},
                            {"name": "Tool", "type": "executable", "dependencies": [{"target": ["Narrow", null]}]},
                            {"name": "Kit Tests", "type": "test", "dependencies": []}]}
                        """#,
                        to: "answers/dump"
                    )
                    _ = try await Self.run(stage, exit: 1)
                    let folder = "/kit/.build/conformances"
                    let builds = try stage.calls.filter { $0.hasPrefix("swift build ") }
                    #expect(builds.contains { $0.contains("\(folder)/probe-added ") })
                    let inside = builds.filter { $0.contains("\(folder)/added-kit ") }
                    #expect(inside.allSatisfy { $0.contains("--target ") })
                    #expect(Swift.Set(inside.map { $0.split(separator: " ").drop { $0 != "--target" }.dropFirst().first }) == ["Narrow", "Tool"])
                }

                @Test(.hang)
                func `a package whose every conformance is declared is green, and one without a type is empty`() async throws {
                    let whole = try Self.stage("public struct Whole: Hashable, Sendable { let c: C }\n", rules: [Self.refuses("Sendable", "Whole", in: "probe-removed/")])
                    #expect(
                        try await Self.run(whole, exit: 0).out
                            == "Kit: 1 public structs and enums with a value\n"
                            + "green: 1 types; 0 possible and missing, 0 declared and inferred, 0 not asked (0 not judged), 0 absent on this platform, 0 left out, 0 declared with a reason\n"
                    )
                    let empty = try Self.stage("public enum Space {}\n")
                    #expect(try await Self.run(empty, exit: 0).out == "empty: kit has no public struct or enum with a value\n")
                    #expect(try await Self.run(empty, "--json", exit: 0).out == "{\"package\":\"kit\",\"state\":\"empty\",\"types\":0}\n")
                    #expect(try empty.calls.isEmpty)
                }

                @Test(.hang)
                func `a conformance that does not build in the copy is no finding, and its line says why`() async throws {
                    let stage = try Self.stage(
                        "public struct Plain { let c: C }\n",
                        rules: [
                            Self.refuses("Equatable", "Plain"), Self.refuses("Hashable", "Plain"),
                            "added-kit/\textension Plain: Swift.Hashable\terror: C is not Hashable", "added-kit/\tlet c\twarning: unused",
                        ]
                    )
                    let ended = try await Self.run(stage, "--json", exit: 1)
                    #expect(ended.out.contains(#""conformance":"Hashable","state":"missing","frozen":false,"generic":false,"message":"C is not Hashable"}"#))
                    #expect(ended.out.contains(#""possible and missing":1,"#))
                }

                @Test(.hang)
                func `what a build blames on no addition fails those of its file, and else leaves all not judged`() async throws {
                    let refused = [Self.refuses("Equatable", "Plain"), Self.refuses("Hashable", "Plain")]
                    let filed = try Self.stage("public struct Plain { let c: C }\n", rules: refused + ["added-kit/\tlet c\terror: C is gone"])
                    let first = try await Self.run(filed, "--json", exit: 0)
                    #expect(first.out.split(separator: "\n").count { $0.contains(#""message":"the build failed in its file: C is gone"}"#) } == 2)
                    let sent = try Self.stage(
                        "public struct Plain { let c: C }\n",
                        rules: [
                            Self.refuses("Sendable", "Plain"),
                            "added-kit/\tSendable\tmacro /other/Path.swift:1:5: warning: stored property 'c' of 'Sendable'-conforming struct 'Plain' has non-Sendable type 'C'",
                            "added-kit/\tSendable\tmacro <unknown>:0: error: only when added",
                        ]
                    )
                    #expect(try await Self.run(sent, "--json", exit: 0).out.contains("only when added"))
                    let other = try Self.stage("public struct Plain { let c: C }\n", rules: refused + ["added-kit/\telsewhere\terror: it is broken"])
                    try other.write("let elsewhere = 1\n", to: "kit/Sources/Other/Other.swift")
                    let second = try await Self.run(other, "--json", exit: 1)
                    #expect(second.out.split(separator: "\n").count { $0.contains("the copy does not build: ") && $0.contains("Other.swift:1: it is broken") } == 2)
                    #expect(second.out.contains(#""state":"red""#))
                    #expect(second.out.contains(#""not judged":2,"#))
                    let told = try await Self.run(other, exit: 1).out
                    #expect(told.contains("    not judged\tPlain\tEquatable\tthe copy does not build: "))
                    #expect(told.contains("    not judged\tPlain\tHashable\tthe copy does not build: "))
                    #expect(told.contains("(2 not judged)"))
                }

                @Test(.hang)
                func `a conformance that is declared unavailable is no finding and not left unjudged`() async throws {
                    let stage = try Self.stage(
                        "public struct Plain { let c: C }\n",
                        rules: ["probe/\task(equatable: Kit::Plain.self)\terror: conformance of 'Plain' to 'Equatable' is unavailable"]
                    )
                    let ended = try await Self.run(stage, "--json", exit: 0)
                    #expect(ended.out.contains(#""conformance":"Equatable","state":"unavailable""#))
                    #expect(ended.out.contains(#""possible and missing":0,"declared and inferred":0,"unknown":0,"not judged":0,"absent":0,"#))
                }

                @Test(.hang)
                func `a type whose name the module's own name makes ambiguous is asked again with the module named`() async throws {
                    let stage = try Self.stage(
                        "public enum Kit { public struct Plain { let a: Int } }\n",
                        rules: ["probe/\task(equatable: Kit.Plain.self)\terror: ambiguous use of 'Plain'"]
                    )
                    let ended = try await Self.run(stage, "--json", exit: 0)
                    #expect(try stage.text("kit/.build/conformances/probe/Sources/ConformanceProbe/Probe.swift").contains("ask(equatable: Kit::Kit.Plain.self)"))
                    #expect(ended.out.contains(#""type":"Kit.Plain","conformance":"Equatable","state":"inferred""#), "\(ended.out)")
                    #expect(ended.out.contains(#""unknown":0,"#))
                }

                @Test(.hang)
                func `an addition that only the default traits refuse is found while the others are narrowed`() async throws {
                    let stage = try Self.stage(
                        "public struct Plain { let c: C }\n",
                        rules: [
                            Self.refuses("Equatable", "Plain"), Self.refuses("Hashable", "Plain"),
                            "default \textension Plain: Swift.Hashable\tmacro <unknown>:0: error: only by default",
                        ],
                        traits: ["Extra"]
                    )
                    let ended = try await Self.run(stage, "--json", exit: 1)
                    #expect(ended.out.contains(#""possible and missing":1,"#), "\(ended.out)")
                    #expect(ended.out.contains("only by default"))
                }

                @Test(.hang)
                func `a declared Sendable that nothing can be taken from is not asked about again`() async throws {
                    let stage = try Self.stage(
                        "public enum Color: Sendable { case red }\n",
                        rules: ["removed-kit/\tpublic enum Color {\tmacro /other/Path.swift:1:5: error: a path captured in a @Sendable closure"]
                    )
                    let ended = try await Self.run(stage, exit: 0)
                    #expect(ended.out.contains("; 0 possible and missing, 0 declared and inferred, 0 not asked (0 not judged), "))
                    #expect(try stage.calls.count { $0.hasPrefix("swift build ") && $0.contains("/probe-removed ") } == 3)
                }

                @Test(.hang)
                func `a conformance that only the default traits refuse is no finding`() async throws {
                    let stage = try Self.stage(
                        "public struct Plain { let c: C }\n",
                        rules: [Self.refuses("Equatable", "Plain"), "default \textension Plain: Swift.Equatable\terror: only by default"],
                        traits: ["Extra"]
                    )
                    let ended = try await Self.run(stage, "--json", exit: 0)
                    #expect(ended.out.contains(#""message":"only by default""#))
                    #expect(try stage.text("kit/.build/conformances/probe/Package.swift").contains(#"traits: ["Extra"]"#))
                }

                @Test(.hang)
                func `a Sendable that a warning refuses by the type's name is not added`() async throws {
                    let stage = try Self.stage(
                        "public struct Plain { let c: C }\n",
                        rules: [Self.refuses("Sendable", "Plain"), "added-kit/\tlet c\twarning: stored property 'c' of 'Sendable'-conforming struct 'Plain' has non-Sendable type 'C'"]
                    )
                    let ended = try await Self.run(stage, "--json", exit: 0)
                    #expect(ended.out.contains(#""conformance":"Sendable","state":"missing","frozen":false,"generic":false,"message":"stored property 'c' of "#))
                }

                @Test(.hang)
                func `a question the compiler cannot answer makes the package red, unless a given type is at fault`() async throws {
                    let source = "public struct Pair<T: P> { let t: T }\n"
                    let blind = try Self.stage(source, rules: ["probe/\task(sendable: Kit::Pair\terror: cannot find type 'P'"])
                    let red = try await Self.run(blind, exit: 1)
                    #expect(red.out.contains("    not judged\tPair\tSendable\tcannot find type 'P'\n"))
                    #expect(red.out.contains(" 1 not asked (1 not judged), "))
                    let given = try Self.stage(source, rules: ["probe/\task(sendable: Kit::Pair\terror: type 'Int' does not conform to protocol 'P'"])
                    let green = try await Self.run(given, exit: 0)
                    #expect(green.out.contains("    unknown\tPair\tSendable\ttype 'Int' does not conform to protocol 'P'\n"))
                    #expect(green.out.contains(" 1 not asked (0 not judged), "))
                    let bound = try Self.stage("public struct Pair<T: AnyObject> { let t: T }\n", rules: ["probe/\task(sendable: Kit::Pair\terror: type 'Int' does not conform to protocol 'P'"])
                    #expect(try await Self.run(bound, exit: 1).out.contains("    not judged\tPair\tSendable\t"))
                }

                @Test(.hang)
                func `a type that stores a type of the C library is left out with that reason, and nothing is added to it`() async throws {
                    let source = """
                        public struct Information { let cValue: siginfo_t }
                        public struct Handle: ~Copyable { let rawValue: pthread_t }

                        """
                    let stage = try Self.stage(
                        source,
                        rules: [Self.refuses("Sendable", "Information"), Self.refuses("Equatable", "Handle"), Self.refuses("Hashable", "Handle")]
                    )
                    try stage.write("siginfo_t pthread_t", to: "answers/foreign")
                    let ended = try await Self.run(stage, "--write", exit: 0)
                    #expect(ended.out.contains("    left out\tInformation\tSendable\tInformation stores siginfo_t: \(Source::Source.Swift.Conformance.Foreign.marker)\n"))
                    #expect(ended.out.contains("    left out\tHandle\tEquatable\tHandle stores pthread_t: "))
                    #expect(ended.out.contains("    left out\tHandle\tHashable\tHandle stores pthread_t: "))
                    #expect(ended.out.contains("0 possible and missing"))
                    #expect(try stage.text("kit/Sources/Kit/Kit.swift") == source)
                }

                @Test(.hang)
                func `a type of another platform is absent, and one with a pack on its path is not asked`() async throws {
                    let source = "#if os(macOS)\npublic struct Apple { let a: Int }\n#endif\npublic struct Fixed<each T> { let a: Int }\n"
                    let stage = try Self.stage(source, rules: ["probe/\t#warning(\"absent\twarning: absent on this platform"])
                    let ended = try await Self.run(stage, exit: 0)
                    #expect(ended.out.contains("    unknown\tFixed\ta type on its path has a pack\n"))
                    #expect(ended.out.contains("green: 2 types; 0 possible and missing, 0 declared and inferred, 1 not asked (0 not judged), 3 absent on this platform, "))
                    let json = try await Self.run(stage, "--json", exit: 0)
                    #expect(json.out.contains(#"{"target":"Kit","type":"Fixed","state":"unknown","message":"a type on its path has a pack"}"#))
                    #expect(json.out.contains(#""type":"Apple","conformance":"Sendable","state":"absent""#))
                }

                @Test(.hang)
                func `a type that holds a secret is left out, with the reason`() async throws {
                    let source = "public struct Key { let raw: Int; func use() { CPU.Secret.mark(raw) } }\n"
                    let stage = try Self.stage(source)
                    let why = "it holds a secret, raw, and the equality the compiler writes stops at the first difference"
                    let ended = try await Self.run(stage, exit: 0)
                    #expect(ended.out.contains("    left out\tKey\tEquatable\t\(why)\n    left out\tKey\tHashable\t\(why)\n"))
                    #expect(ended.out.contains(" 2 left out, "))
                    let json = try await Self.run(stage, "--json", exit: 0)
                    #expect(json.out.contains(#"{"target":"Kit","type":"Key","conformance":"Hashable","state":"left out","message":"\#(why)"}"#))
                }

                @Test(.hang)
                func `a type that stores a syntax node gets no equality, and the copy is as it was`() async throws {
                    let source = "import SwiftSyntax\npublic struct Call { let node: TokenSyntax }\npublic struct Around { let call: Call }\npublic struct Plain { let a: Int }\n"
                    let types = ["Call", "Around", "Plain"]
                    let marker = Source::Source.Swift.Conformance.Holding.marker
                    let stage = try Self.stage(source, rules: types.map { Self.refuses("Equatable", $0) } + ["added-kit/\tconformanceNode((TokenSyntax).self)\twarning: \(marker)"])
                    let ended = try await Self.run(stage, exit: 1)
                    let why = "Call stores TokenSyntax: \(marker), so two equal sources would be unequal"
                    #expect(ended.out.contains("    left out\tCall\tEquatable\t\(why)\n    left out\tAround\tEquatable\t\(why)\n    possible and missing\tPlain\tEquatable\n"))
                    #expect(ended.out.contains("1 possible and missing"))
                    #expect(ended.out.contains(" 2 left out, "))
                    #expect(try stage.text("kit/.build/conformances/added-kit/Sources/Kit/Kit.swift") == source + "\nextension Plain: Swift.Equatable {}\n")
                    #expect(try await Self.run(stage, "--json", exit: 1).out.contains(#""type":"Call","conformance":"Equatable","state":"left out""#))
                }

                @Test(.hang)
                func `a stored type the compiler does not know is asked no more, and a copy that builds for no other reason is named`() async throws {
                    let source = "import SwiftSyntax\npublic struct Call { let node: Gone }\n"
                    let settled = try Self.stage(source, rules: [Self.refuses("Equatable", "Call"), "added-kit/\tconformanceNode((Gone).self)\terror: cannot find 'Gone'"])
                    #expect(try await Self.run(settled, exit: 1).out.contains("    possible and missing\tCall\tEquatable\n"))
                    let broken = try Self.stage(source, rules: [Self.refuses("Equatable", "Call"), "added-kit/\timport SwiftSyntax\terror: no such module"])
                    let ended = try await Self.run(broken, exit: 2)
                    #expect(ended.err.contains("the copy that asks which stored types are syntax nodes does not build: "))
                    #expect(ended.err.contains("/Sources/Kit/Kit.swift:1: no such module"))
                }

                @Test(.hang)
                func `a removal whose error names no judged type is narrowed to the declaration the package needs`() async throws {
                    let stage = try Self.stage(
                        "public enum Color: Sendable { case red }\n",
                        rules: ["removed-kit/\tpublic enum Color {\tmacro /other/Path.swift:1:5: error: a path captured in a @Sendable closure"]
                    )
                    try stage.write("public enum Shade: Sendable { case dark }\n", to: "kit/Sources/Kit/Shade.swift")
                    let ended = try await Self.run(stage, exit: 1)
                    #expect(ended.out.contains("    declared and inferred\tShade\tSendable\t"))
                    #expect(!ended.out.contains("declared and inferred\tColor"))
                    #expect(ended.out.contains("0 not asked (0 not judged)"))
                }

                @Test(.hang)
                func `an addition that fails with an error that names no file is not possible and leaves the others judged`() async throws {
                    let stage = try Self.stage(
                        "public struct Plain { let c: C }\n",
                        rules: [
                            Self.refuses("Equatable", "Plain"), Self.refuses("Hashable", "Plain"),
                            "added-kit/\textension Plain: Swift.Hashable\tmacro <unknown>:0: error: expression uses unsafe constructs",
                        ]
                    )
                    let ended = try await Self.run(stage, "--json", exit: 1)
                    #expect(ended.out.contains(#""possible and missing":1,"#))
                    #expect(ended.out.contains(#""not judged":0,"#))
                    #expect(ended.out.contains("expression uses unsafe constructs"))
                }

                @Test(.hang)
                func `a conformance declared under a condition that the given types miss is no finding`() async throws {
                    let stage = try Self.stage(
                        "public struct Held<T> { let t: T }\nextension Held: Sendable where T: Sendable {}\n",
                        rules: ["probe/\task(sendable: Kit::Held\terror: type 'Held<Int>' does not conform to protocol 'Sendable'"]
                    )
                    let ended = try await Self.run(stage, exit: 0)
                    #expect(ended.out.contains("    left out\tHeld\tSendable\tit declares Sendable under a condition"))
                    #expect(ended.out.contains("0 possible and missing"))
                }

                @Test(.hang)
                func `a declared Sendable stays when the package or the probe needs it`() async throws {
                    let source = "public enum Color: Sendable { case red }\n"
                    let needed = try Self.stage(source, rules: ["removed-kit/\tpublic enum Shade {\terror: 'Color' must be Sendable"])
                    try needed.write("public enum Shade: Sendable { case dark }\n", to: "kit/Sources/Kit/Shade.swift")
                    let kept = try await Self.run(needed, exit: 0)
                    #expect(kept.out.contains("; 0 possible and missing, 0 declared and inferred, "))
                    let apart = try Self.stage(source, rules: ["removed-kit/\tpublic enum Color {\terror: a value is not Sendable"])
                    try apart.write("public enum Shade: Sendable { case dark }\n", to: "kit/Sources/Kit/Shade.swift")
                    let ended = try await Self.run(apart, exit: 1)
                    #expect(ended.out.contains("    declared and inferred\tShade\tSendable\t"))
                    #expect(ended.out.contains("; 0 possible and missing, 1 declared and inferred, "))
                    let filed = try Self.stage(source, rules: ["removed-kit/\tpublic enum Color {\terror: a value is not Sendable"])
                    #expect(try await Self.run(filed, exit: 0).out.contains("; 0 possible and missing, 0 declared and inferred, "))
                    let other = try Self.stage(source, rules: ["removed-kit/\telsewhere\terror: it is broken"])
                    try other.write("let elsewhere = 1\n", to: "kit/Sources/Other/Other.swift")
                    let left = try await Self.run(other, exit: 1).out
                    #expect(left.contains("    not judged\tColor\tSendable\tthe copy without the declared Sendable does not build: "))
                    #expect(left.contains("Other.swift:1: it is broken"))
                    #expect(left.contains("red: 1 types; 0 possible and missing, 0 declared and inferred, "))
                }

                @Test(.hang)
                func `a declared Sendable that a macro expansion needs is restored by its qualified name`() async throws {
                    let needs = "stored property 'request' of 'Sendable'-conforming struct 'Input' has non-Sendable type 'Kit.Archive.Request'"
                    let source = "public enum Archive {\n    public struct Request: Sendable {\n        public let a: Int\n    }\n}\n"
                    let stage = try Self.stage(source, rules: ["removed-kit/\tpublic struct Request {\tmacro expansion @Interface:8:5: error: \(needs)"])
                    let ended = try await Self.run(stage, exit: 0)
                    #expect(ended.out.contains("green: 1 types; 0 possible and missing, 0 declared and inferred, "))
                    #expect(!ended.out.contains("not judged\tArchive.Request"))
                }

                @Test(.hang)
                func `a declared Sendable with a reason that names an open issue is no finding`() async throws {
                    let source = "public enum Color: Sendable { case red }\n"
                    let place = Source::Source.Swift.Conformance.Reading(source, file: "Sources/Kit/Kit.swift").resolved[0].identity
                    let reason = #"[{"place": "\#(place.name)", "digest": "\#(place.digest)", "claim": "toolchain", "reason": "rule-codes/toolchain-issues#1 needs it", "writer": 1}]"#
                    let stage = try Self.stage(source, rules: [])
                    try stage.tool("gh", "cat \"$ANSWERS/issue\"")
                    try stage.write(reason, to: "kit/Tests/Fixtures/Reasons.json")
                    try stage.write("open\n", to: "answers/issue")
                    let green = try await Self.run(stage, exit: 0)
                    #expect(green.out.contains("    declared with a reason\tColor\tSendable\t"))
                    #expect(green.out.contains(", 0 declared and inferred, "))
                    #expect(green.out.contains(", 1 declared with a reason\n"))
                    try stage.write("closed\n", to: "answers/issue")
                    let red = try await Self.run(stage, exit: 1)
                    #expect(red.out.contains("\tits reason names rule-codes/toolchain-issues#1, which is no open issue\n"))
                    #expect(red.out.contains(", 1 declared and inferred, "))
                }

                @Test(.hang)
                func `with --write each finding that keeps the tests passing is written, and the other is named with its reason`() async throws {
                    let stage = try Self.stage()
                    try stage.write("extension Plain: Swift.Hashable\n", to: "answers/untested")
                    try stage.write("Test hashes failed\n", to: "answers/tested")
                    let ended = try await Self.run(stage, "--write", exit: 1)
                    #expect(
                        ended.out.hasPrefix(
                            "written\tremoved\tColor\tSendable\nwritten\tadded\tPlain\tEquatable\n"
                                + "not written\tadded\tPlain\tHashable\tits tests do not pass: Test hashes failed\n"
                        )
                    )
                    #expect(ended.out.hasSuffix("; 2 written, 1 not written\n"))
                    let text = try stage.text("kit/Sources/Kit/Kit.swift")
                    #expect(text == Self.kit.replacing("Color: Sendable", with: "Color") + "\nextension Plain: Swift.Equatable {}\n")
                }

                @Test(.hang)
                func `with --write and JSON a finding says whether it was written, and all written is green`() async throws {
                    let stage = try Self.stage()
                    let ended = try await Self.run(stage, "--write", "--json", exit: 0)
                    #expect(ended.out.split(separator: "\n").count { $0.contains(#","written":true"#) } == 3)
                    #expect(ended.out.hasSuffix(#""declared with a reason":0,"written":3,"unwritten":0}"# + "\n"))
                    #expect(try stage.text("kit/Sources/Kit/Kit.swift").hasSuffix("\nextension Plain: Swift.Equatable {}\nextension Plain: Swift.Hashable {}\n"))
                    let refused = try Self.stage()
                    try refused.write("Plain: Swift.Hashable\n", to: "answers/untested")
                    let red = try await Self.run(refused, "--write", "--json", exit: 1)
                    #expect(red.out.contains(#","written":false,"unwritten":"its tests do not pass: ""#))
                }

                @Test(.hang)
                func `with --write nothing is written into a package that did not pass before`() async throws {
                    let stage = try Self.stage()
                    try stage.write("public struct\n", to: "answers/untested")
                    let ended = try await Self.run(stage, "--write", exit: 1)
                    #expect(ended.out.split(separator: "\n").count { $0.hasPrefix("not written\t") && $0.contains("the package does not pass before the change: ") } == 3)
                    #expect(try stage.text("kit/Sources/Kit/Kit.swift") == Self.kit)
                }

                @Test(.hang)
                func `a proof builds with the default traits, then tests, and builds where there is no test`() async throws {
                    let stage = try Self.stage(rules: ["default \tstruct Inner\terror: by default", "all \tstruct Held\terror: with every trait"])
                    try stage.write("struct\n", to: "answers/untested")
                    try stage.write("error: no tests found\n", to: "answers/tested")
                    await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                        try await Fleet.Instance.$current.withValue(.tested) {
                            try Fleet.Application.Stage.enter(root, ["ANSWERS": "\(root)/answers"])
                            func proof(traited: Swift.Bool) async throws -> Swift.String? {
                                try await Fleet.Application.Conformances.Writer(root: "\(root)/kit", originals: [:], traited: traited).proof([])
                            }
                            #expect(try await proof(traited: true) == "it does not build with its default traits: \(root)/kit/Sources/Kit/Kit.swift:5: by default")
                            #expect(try await proof(traited: false)?.hasPrefix("it does not build: ") == true)
                            try Fleet.Application.Compose.write("", at: "\(root)/answers/rules")
                            #expect(try await proof(traited: false) == nil)
                            try Fleet.Application.Compose.write("/a.swift:3:1: error: bad\n", at: "\(root)/answers/tested")
                            #expect(try await proof(traited: true) == "it does not build: /a.swift:3: bad")
                            try Fleet.Application.Compose.write("one\ntwo\n", at: "\(root)/answers/broken")
                            #expect(try await proof(traited: true) == "it does not build with its default traits: one two")
                        }
                    }
                }

                private static func types(_ count: Swift.Int) -> [Swift.String] { (1...count).map { "T\($0)" } }

                @Test(.hang)
                func `answers that come one at a time are waited for as long as one comes, in the probe and in the copy`() async throws {
                    let many = Self.types(9)
                    let source = many.map { "public struct \($0) { let c: C }\n" }.joined()
                    let probed = try Self.stage(source, rules: many.map { Self.refuses("Equatable", $0) })
                    try probed.write("probe", to: "answers/single")
                    #expect(try await Self.run(probed, exit: 1).out.contains("; 9 possible and missing, "))

                    let rules = many.flatMap { [Self.refuses("Equatable", $0), Self.refuses("Hashable", $0)] }
                    let added = ["Equatable", "Hashable"].flatMap { name in many.map { "added-kit/\textension \($0): Swift.\(name)\terror: \($0) is not \(name)" } }
                    let copied = try Self.stage(source, rules: rules + added)
                    try copied.write("added", to: "answers/single")
                    let ended = try await Self.run(copied, "--json", exit: 0)
                    #expect(ended.out.split(separator: "\n").count { $0.contains(#" is not "#) } == 18)
                }

                @Test(.hang)
                func `stored types that the compiler refuses one at a time are asked until each is answered`() async throws {
                    let many = Self.types(13)
                    let source = "import SwiftSyntax\n" + many.map { "public struct \($0) { let c: C\($0) }\n" }.joined()
                    let stage = try Self.stage(source, rules: [Self.refuses("Equatable", "T1")] + many.map { "added-kit/\tconformanceNode((C\($0)).self)\terror: cannot find 'C\($0)'" })
                    try stage.write("added", to: "answers/single")
                    #expect(try await Self.run(stage, exit: 1).out.contains("    possible and missing\tT1\tEquatable\n"))
                }

                @Test(.hang)
                func `declared conformances that are needed one at a time are each restored`() async throws {
                    let many = Self.types(9)
                    let stage = try Self.stage("", rules: many.map { "removed-kit/\tpublic enum \($0) {\terror: a value is not Sendable" })
                    for type in many { try stage.write("public enum \(type): Sendable { case a }\n", to: "kit/Sources/Kit/\(type).swift") }
                    try stage.write("probe-removed", to: "answers/single")
                    let ended = try await Self.run(stage, exit: 0)
                    #expect(ended.out.contains("green: 9 types; 0 possible and missing, 0 declared and inferred, "))
                    #expect(try stage.calls.count { $0.contains("/probe-removed") && $0.hasPrefix("swift build ") } == 9)
                }

                @Test(.hang)
                func `one type called not Sendable restores each whose Sendable nothing else gives, unless the package sets an isolation`() async throws {
                    let many = Self.types(9)
                    let said = "stored property 't' of 'Sendable'-conforming struct 'Held' has non-Sendable type"
                    func stage(_ manifest: Swift.String = "") throws -> Fleet.Application.Stage {
                        let stage = try Self.stage("", rules: many.map { "removed-kit/\tpublic enum \($0) {\terror: \(said) '\($0)'" })
                        for type in many { try stage.write("public enum \(type): Sendable { case a }\n", to: "kit/Sources/Kit/\(type).swift") }
                        try stage.write("probe-removed", to: "answers/single")
                        try stage.write(stage.text("kit/Package.swift") + manifest, to: "kit/Package.swift")
                        return stage
                    }
                    func builds(_ stage: Fleet.Application.Stage) async throws -> Swift.Int {
                        let ended = try await Self.run(stage, exit: 0)
                        #expect(ended.out.contains("green: 9 types; 0 possible and missing, 0 declared and inferred, "))
                        return try stage.calls.count { $0.contains("/probe-removed") && $0.hasPrefix("swift build ") }
                    }
                    #expect(try await builds(stage()) == 1)
                    #expect(try await builds(stage("// .defaultIsolation(MainActor.self)\n")) == 9)
                }

                @Test(.hang)
                func `an addition that fails leaves the file of another as it was added, and does not write it again`() async throws {
                    let refused = ["Plain", "Other"].map { Self.refuses("Equatable", $0) }
                    let stage = try Self.stage("public struct Plain { let c: C }\n", rules: refused + ["added-kit/\textension Plain: Swift.Equatable\terror: C is not Equatable"])
                    try stage.write("public struct Other { let a: Int }\n", to: "kit/Sources/Kit/Other.swift")
                    try stage.write("Sources/Kit/Other.swift", to: "answers/watched")
                    let ended = try await Self.run(stage, exit: 1)
                    let places = try stage.text("answers/places").split(separator: "\n").filter { $0.contains("/added-kit/") }
                    #expect(places.count == 2 && Swift.Set(places).count == 1, "\(places)")
                    #expect(ended.out.contains("    possible and missing\tOther\tEquatable\n"))
                    #expect(ended.out.contains("; 1 possible and missing, "))
                    #expect(try stage.text("kit/.build/conformances/added-kit/Sources/Kit/Kit.swift") == "public struct Plain { let c: C }\n")
                }

                @Test(.hang)
                func `a build that ends without an error line is told by its last lines`() async throws {
                    let plain = "public struct Plain { let c: C }\n"
                    let copied = try Self.stage(plain, rules: [Self.refuses("Equatable", "Plain"), "added-kit/\tlet c\tfatal: the compiler stopped"])
                    #expect(try await Self.run(copied, "--json", exit: 1).out.contains(":1:5: fatal: the compiler stopped\"}"))
                    let asked = try Self.stage("import SwiftSyntax\n" + plain, rules: [Self.refuses("Equatable", "Plain"), "added-kit/\tlet c\tfatal: the compiler stopped"])
                    let ended = try await Self.run(asked, exit: 2)
                    #expect(ended.err.contains("syntax nodes does not build: "))
                    #expect(ended.err.contains(":2:5: fatal: the compiler stopped"))
                }

                @Test(.hang)
                func `a parameter bound to the package's own protocol is given its type, which may be at fault`() async throws {
                    let source = "public protocol P {}\npublic struct Given: P { let a: Int }\npublic struct Box<T: P> { let t: T }\n"
                    let stage = try Self.stage(source, rules: ["probe/\task(sendable: Kit::Box<Kit::Given>.self)\terror: type 'Given' does not conform to protocol 'Q'"])
                    let ended = try await Self.run(stage, exit: 0)
                    #expect(ended.out.contains("    unknown\tBox\tSendable\ttype 'Given' does not conform to protocol 'Q'\n"))
                }

                @Test(.hang)
                func `a parameter bound to a dependency's protocol is asked again without a stand-in type`() async throws {
                    let source = "public struct Box<T: HTTP.Coder> { let t: Swift.Int }\n"
                    let stage = try Self.stage(source, rules: ["probe/\task(sendable: Kit::Box<Swift.Int>.self)\terror: type 'Int' does not conform to protocol 'Coder'"])
                    let ended = try await Self.run(stage, exit: 0)
                    #expect(ended.out.contains("green: 1 types; "))
                    #expect(!ended.out.contains("unknown"))
                    #expect(ended.out.contains(", 0 not asked (0 not judged), "))
                }

                @Test(.hang)
                func `a warning at a question leaves its answer`() async throws {
                    let stage = try Self.stage("public struct Plain { let a: Int }\n", rules: ["probe/\task(sendable: \twarning: unused"])
                    #expect(try await Self.run(stage, exit: 0).out.contains("green: 1 types; "))
                }

                @Test(.hang)
                func `changes that stand twice are refused once when the package did not pass before`() async throws {
                    let stage = try Self.stage()
                    try stage.write("public struct\n", to: "answers/untested")
                    await #expect(processExitsWith: .success) { [root = stage.root as Swift.String] in
                        try await Fleet.Instance.$current.withValue(.tested) {
                            try Fleet.Application.Stage.enter(root, ["ANSWERS": "\(root)/answers"])
                            let subject = Source::Source.Swift.Conformance.Subject(name: "Plain", kind: .struct, file: "Sources/Kit/Kit.swift")
                            let change = Source::Source.Swift.Conformance.Change.addition(.init(subject: subject, conformance: .equatable, parameters: []))
                            let refused = try await Fleet.Application.Conformances.written([change, change], root: "\(root)/kit", files: ["Sources/Kit/Kit.swift"], traited: false)
                            #expect(refused.count == 1)
                        }
                    }
                }

                @Test(.hang)
                func `a package that cannot be asked is named, with the status 2`() async throws {
                    let stage = try Self.stage()
                    try stage.write("error: no such dependency\n", to: "answers/broken")
                    #expect(try await Self.run(stage, exit: 2).err.contains("the package does not build: error: no such dependency"))
                    try stage.write("1", to: "answers/evaluated")
                    #expect(try await Self.run(stage, exit: 2).err.contains("the manifest does not evaluate: "))
                    try stage.write("let package = 1\n", to: "kit/Package.swift")
                    #expect(try await Self.run(stage, exit: 2).err.contains("Package.swift names no package"))
                }

                @Test(.hang)
                func `a folder that cannot be read or copied is refused`() async throws {
                    let stage = try Fleet.Application.Stage()
                    #expect(throws: Fleet.Error.self) { try Fleet.Application.Conformances.absolute("\(stage.root)/gone") }
                    await #expect(throws: Fleet.Error.self) {
                        try await Fleet.Application.Conformances.copy("\(stage.root)/gone", to: "\(stage.root)/copy", build: ".build")
                    }
                }

                @Test(.hang)
                func `a copy leaves out the build folders and Git's, and follows links when asked`() async throws {
                    let stage = try Fleet.Application.Stage()
                    for file in ["a.txt", ".build/b", ".git/c", "out/d"] { try stage.write("x", to: "it's/\(file)") }
                    let linked = try await Fleet.Application.Sweep.Lint.run(["ln", "-s", "a.txt", "\(stage.root)/it's/link"])
                    #expect(linked.code == 0)
                    for (isFollowed, kind) in [(false, "symbolic link"), (true, "regular file")] {
                        try await Fleet.Application.Conformances.copy("\(stage.root)/it's", to: "\(stage.root)/copy", build: "/w/out/", following: isFollowed)
                        for file in [".build", ".git", "out"] { #expect(try !stage.exists("copy/\(file)")) }
                        #expect(try stage.text("copy/a.txt") == "x")
                        let found = try await Fleet.Application.Sweep.Lint.run(["find", "\(stage.root)/copy/link", "-type", isFollowed ? "f" : "l"])
                        #expect(!found.out.isEmpty, "\(kind)")
                    }
                }
            #endif
        }
    }
#endif
