#if Command
    package import Command
    import Compiler
    import Compiler_Symbol_Graph
    import Console
    import File_System
    import Git
    import JSON
    import Package_Manager_Model
    import Process
    import Process_Current
    import Product_Macro
    package import Fleet
    import Fleet_Composition
    import Fleet_Fork
    import Version

    extension Fleet.Application.Fork {
        // UNFROZEN: the command will gain options.
        @Memberwise
        package struct Surface: Sendable, Command::Command.`Protocol` {
            package var directories: [Swift.String] = []
            package var work: Swift.String = ""
            package var output: Swift.String = ""
            package var inventory: Swift.String = ""
            package var tag: Swift.String = ""
        }
    }

    extension Fleet.Application.Fork.Surface {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "surface",
                abstract: "Compare the fork's public API with its upstream's, and write each difference.",
                discussion: """
                    Each directory is the checkout of a fork (default: the current directory). A fork's row in \
                    rule.codes' inventory, found by origin's address, names its upstream and the version it matches. \
                    The command clones the upstream at that version's tag, or at --tag, into the work directory, and \
                    has the compiler write the symbol graphs of both packages (`swift package dump-symbol-graph`, public \
                    symbols, no synthesized members); where that dump cannot read a C++ target (`clang -extract-api` reads its \
                    private headers as C), both packages are built instead, the modules of their library products alone are \
                    compared, from `swift symbolgraph-extract`, and a line says so; a C module of such a product makes the \
                    fork not compared; the fork is built from a package of links in the work \
                    directory, so nothing in its checkout is written. Of a package with executable targets only what a \
                    user can import is built: its executables, build plugins and tests are left out. A graph holds what a module declares and what \
                    it re-exports; of a re-exported type the compiler lists only the members written in its body, so \
                    those that the type's own module declares in extensions are read from that module's graph. \
                    Symbols are matched by the compiler's identifier, which holds the module, the \
                    names and a function's types. A gap is an upstream symbol the fork lacks (missing); one it \
                    declares with another access, declaration or extension requirement, in another module, or \
                    deprecated, obsoleted, unavailable or renamed otherwise (different); an upstream conformance, inheritance or default implementation the fork \
                    lacks (relationship); or a symbol or relationship only the fork has (added). A stored `var` \
                    equals a property to get and set. An extension's requirement that its type declares \
                    itself is no requirement, so a member moved from the type into an extension is the same. An `async` function without `@concurrent` or \
                    `nonisolated(nonsending)` is compared as what its package's default makes it: the default is \
                    read from `Package.swift` as a whole (`NonisolatedNonsendingByDefault`), an instance member of an \
                    actor runs on it under either default, a member of a type with a global actor is not told apart, and where a re-exported function runs is not compared, \
                    since its own package's comparison judges it. A declaration marked `@_spi` is compared too: \
                    the dump leaves it out, so `swift symbolgraph-extract -include-spi-symbols` writes the SPI of each module \
                    the build makes importable, and the SPI symbols a package declares are added. It reads the module map of a C target \
                    only where the package's manifest has that target on this platform. An upstream SPI \
                    declaration the fork lacks, declares otherwise or without a relationship is a gap of its own \
                    kind (spi), named with its SPI group, read from the `@_spi` attribute in the source; SPI is API \
                    that the upstream's other packages use. The version that introduces a symbol, `@diagnose` and \
                    an attribute the graph does not print are not compared. The dump turns every trait of a \
                    package on. Where the original declares traits that are off by default, both packages are therefore compared twice, with every trait on and \
                    with the default ones alone, from a build with these; a gap of either counts, and one line names the traits. The revision that each package was \
                    resolved at is printed as SwiftPM prints it. On macOS the original is compared as it is at the minimum \
                    version of macOS the fork declares: a declaration that it obsoletes at or below that version, which \
                    the compiler refuses there in the original too, is not missing when the fork's graph lacks it. One line \
                    names each such declaration, with their count, to check the fork's README against. Where the original \
                    does not build with the versions its Package.resolved pins, that file is removed from the clone, the \
                    build is tried once more, and the output says so with the first error. The gaps are \
                    written as JSON Lines to --output (default: surface.jsonl in the first fork's work directory), \
                    each with the version the fork matches and the tag it was compared with. \
                    Each fork gets one line: its counts, or why it was not compared, with the first compiler error \
                    when a build failed; the other forks are still compared. rule.codes' inventory lists the fork's accepted \
                    differences; the file is public and needs no sign-in, and where rule.codes cannot be reached the command stops \
                    with status 2 and takes a copy with --inventory. Where the inventory states none with a kind, the fork's README lists them \
                    under a heading `## What differs from …`. Each is one item that starts with the gap's \
                    kind and the symbol in code, with or without its module: "- missing `Box.value`: reason". For a \
                    module the fork leaves out, "- missing `Box.*`: reason" lists every gap of that kind in it. An \
                    item whose symbol is followed by "on Linux", "on macOS" or "on Windows", in any case of letters, as in "- different \
                    `Box.value` on Linux: reason", holds on that platform alone, for a symbol that exists only there. A \
                    gap that an item lists is written with `listed`; an item of these kinds without a gap is a \
                    finding of kind `listed`. An item that starts with another word before its code span, or that names another platform, \
                    accepts nothing and is a finding of kind `unread` that names its line and the word; other text under the heading is written as \
                    `unchecked`. Two kinds state what this command does not judge, and are no gap and no finding: \
                    "- slower `Module.name`: the factor, the cause and its share" for speed, and "- behaviour `Module.name`: what \
                    differs" for what no declaration and no test shows. An input that the fork still sends to the \
                    upstream's engine, or to a framework the upstream used, because a rule.codes package cannot take it yet, \
                    is an item "- fallback `Module.name`: the input, and the issue" under the same heading. It is no gap and no \
                    accepted difference: it is written with the kind `fallback`, and a line says that the fork is not finished and \
                    names each such item. The issue is an open one of a rule.codes package, as owner/name#number or its URL; \
                    an item without one is a finding. The exit status is 0 \
                    when every gap that is missing, different, relationship or spi is listed, every listed item has a gap, every item is read \
                    and every fallback names its open issue, 1 otherwise, 2 when a fork could not be compared. Where \
                    the original does not compile on this platform, and census does not state that it does, nothing is \
                    compared, the output says so, and only the fallbacks can fail the command.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.work,
                    name: .long(.literal("work")),
                    placeholder: "directory",
                    help: .init(abstract: "Where each fork gets a directory for its upstream's clone and the builds (default: under TMPDIR).")
                )
                Command::Command.Option(
                    \.output,
                    name: .long(.literal("output")),
                    placeholder: "file",
                    help: .init(abstract: "The file the gaps are written to, as JSON Lines.")
                )
                Command::Command.Option(
                    \.tag,
                    name: .long(.literal("tag")),
                    placeholder: "version",
                    help: .init(abstract: "The upstream's tag to compare with, such as a newer one (default: the version the fork matches).")
                )
                Command::Command.Option(
                    \.inventory,
                    name: .long(.literal("inventory")),
                    placeholder: "path",
                    help: .init(abstract: Fleet.Inventory.help)
                )
                Command::Command.Positional<Self, Swift.String>.Many(
                    \.directories,
                    name: "directories",
                    placeholder: "directory",
                    arity: .atLeast(0),
                    help: .init(abstract: "A fork's checkout (default: the current directory).")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            var lines = ""
            var file = output
            var written = false
            var failed = false
            var unmeasured = false
            for directory in directories.isEmpty ? ["."] : directories {
                do throws(Fleet::Fleet.Error) {
                    let checked = try await check(directory)
                    lines += checked.lines
                    if checked.failed { failed = true }
                    if file.isEmpty { file = "\(checked.work)/surface.jsonl" }
                    try Fleet.Application.Compose.write(lines, at: file)
                    written = true
                } catch {
                    print(Fleet::Fleet.Fork.Surface.line(unmeasured: directory, reason: "\(error)"))
                    unmeasured = true
                }
            }
            if written { print("rule codes fork surface: the gaps are in \(file)") }
            Process.Exit.normal(unmeasured ? 2 : failed ? 1 : 0)
        }
    }

    extension Fleet.Application.Fork.Surface {
        static let left: Swift.Set<Swift.String> = [".build", ".git", ".source", ".swiftpm", "Package.resolved"]

        static let usual = ["--traits", Fleet::Fleet.Fork.Traits.usual]

        static let dump = ["dump-symbol-graph", "--minimum-access-level", "public", "--skip-synthesized-members"]

        static let all = ["--enable-all-traits"]

        static let extraction = "<extract-api-includes>"

        func check(
            _ directory: Swift.String,
            on platform: Swift.String = Fleet.Application.Compose.platformName
        ) async throws(Fleet::Fleet.Error) -> (lines: Swift.String, work: Swift.String, failed: Swift.Bool) {
            let (found, checkout) = try await Fleet.Application.Fork.subject(of: directory, inventory: inventory)
            var compared = found
            if !tag.isEmpty { compared.tag = tag }
            let subject = compared
            let work = try Fleet.Application.Fork.work(self.work, tool: "surface", for: subject.repository.description)
            let package = "\(work)/package"
            let clone = "\(work)/upstream"
            let logs = "\(work)/logs"
            try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                for stale in [package, clone, logs] { Fleet.Application.Sweep.remove(stale) }
                try Fleet.Application.Compose.make(package)
                try Fleet.Application.Compose.make(logs)
                try Fleet.Application.Fork.clone(subject.upstream, at: subject.tag, to: clone)
                for entry in try Fleet.Application.Sweep.Graph.entries(of: clone) where entry.hasPrefix("Package") && entry.hasSuffix(".swift") {
                    let text = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(clone)/\(entry)"))
                    try Fleet.Application.Compose.write(Fleet::Fleet.Fork.Surface.importable(manifest: text), at: "\(clone)/\(entry)")
                }
                for entry in try Fleet.Application.Sweep.Graph.entries(of: checkout) where !Self.left.contains(entry) {
                    if entry.hasPrefix("Package"), entry.hasSuffix(".swift") {
                        let text = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(checkout)/\(entry)"))
                        try Fleet.Application.Compose.write(Fleet::Fleet.Fork.Surface.importable(manifest: text), at: "\(package)/\(entry)")
                    } else {
                        try Fleet::Fleet.Composition.link(at: "\(package)/\(entry)", to: "\(checkout)/\(entry)")
                    }
                }
            }
            let sides = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                (upstream: try Self.side(of: clone, roots: [clone]), fork: try Self.side(of: package, roots: [package, checkout]))
            }
            let hasTraits = try await Fleet.Application.Fork.declares(clone)
            let traits = hasTraits ? Fleet::Fleet.Fork.Traits(dump: try await Fleet.Application.Fork.dumped(clone)) : nil
            let all: Compared
            do throws(Fleet::Fleet.Error) {
                all = try await compare(clone, with: package, on: sides, named: "", at: platform, logs: logs)
            } catch {
                guard !(await Fleet.Application.Fork.compiles(subject.repository.description, matching: subject.matches, comparison: "")),
                    let uncompiled = try await Fleet.Application.Fork.uncompiled(clone, log: "\(logs)/original.log")
                else { throw error }
                return try await uncompared(subject, of: checkout, work: work, reason: uncompiled)
            }
            var gaps = all.gaps
            var lines = all.lines
            if let traits, !traits.off.isEmpty {
                var usual: Compared?
                do throws(Fleet::Fleet.Error) {
                    usual = try await compare(clone, with: package, on: sides, named: "-default", at: platform, modules: all.modules, logs: logs)
                } catch {
                    guard let uncompiled = try await Fleet.Application.Fork.uncompiled(clone, log: "\(logs)/original-default.log") else { throw error }
                    print("rule codes fork surface: \(subject.repository): the original does not build with its default traits alone (\(uncompiled))")
                }
                let known = Swift.Set(gaps)
                gaps += usual?.gaps.filter { !known.contains($0) } ?? []
                lines += usual?.lines ?? []
                let on = traits.enabled.isEmpty ? "none" : traits.enabled.joined(separator: ", ")
                let alone = usual.map { ", and with the default traits alone (\($0.symbols) upstream symbols; on: \(on))" } ?? " alone"
                print(
                    "rule codes fork surface: \(subject.repository): compared with every trait of each package on, as `swift package dump-symbol-graph` "
                        + "has it (\(all.symbols) upstream symbols; off by default: \(traits.off.joined(separator: ", ")))\(alone)"
                )
            }
            print(Self.said(lines, of: subject.repository.description), terminator: "")
            func count(_ kind: Fleet::Fleet.Fork.Surface.Gap.Kind) -> Swift.Int { gaps.count { $0.kind == kind } }
            print(
                "rule codes fork surface: \(subject.repository)@\(subject.revision.description.prefix(12)) against \(subject.upstream) "
                    + "\(subject.tag): \(all.symbols) upstream symbols, \(count(.missing)) missing, "
                    + "\(count(.different)) different, \(count(.relationship)) relationships missing, "
                    + "\(count(.added)) added, \(count(.spi)) SPI"
            )
            let accepted = try await Fleet.Application.Fork.accepted(of: subject.repository, at: checkout, inventory: inventory)
            let review = accepted.review(gaps)
            let readme = Fleet.Application.Fork.lines(accepted, stale: review.stale, of: subject)
            let unfinished = try await Fleet.Application.Fork.unfinished(accepted, of: subject, inventory: inventory, tool: "surface")
            print(
                "rule codes fork surface: \(subject.repository): \(review.unlisted.count) gaps not listed in the README, "
                    + "\(review.stale.count) listed without a gap, \(accepted.faulty.count) not read, \(accepted.unchecked.count) README differences not checked"
            )
            let failed = review.unlisted.contains { $0.kind != .added } || !review.stale.isEmpty || !accepted.faulty.isEmpty || unfinished.failed
            let written = gaps.map { $0.json(of: subject, in: review).serialize() + "\n" }.joined()
            return (written + readme + unfinished.lines, work, failed)
        }

        static func said(_ lines: [Swift.String?], of repository: Swift.String) -> Swift.String {
            Swift.Set(lines.compactMap { $0 }).sorted().map { "rule codes fork surface: \(repository): \($0)\n" }.joined()
        }

        private typealias Modules = (upstream: Swift.Set<Swift.String>, fork: Swift.Set<Swift.String>)

        private typealias Compared = (gaps: [Fleet::Fleet.Fork.Surface.Gap], symbols: Swift.Int, lines: [Swift.String?], modules: Modules)

        private typealias Graphs = (theirs: [Compiler.Symbol.Graph], ours: [Compiler.Symbol.Graph])

        private func compare(
            _ clone: Swift.String,
            with package: Swift.String,
            on sides: (upstream: Fleet::Fleet.Fork.Surface.Side, fork: Fleet::Fleet.Fork.Surface.Side),
            named suffix: Swift.String,
            at platform: Swift.String,
            modules: Modules? = nil,
            logs: Swift.String
        ) async throws(Fleet::Fleet.Error) -> Compared {
            var sides = sides
            var found = try await both(clone, with: package, on: sides, named: suffix, modules: modules, traits: Self.usual, logs: logs)
            var note: Swift.String?
            if found == nil {
                let products = (upstream: try await Self.products(of: clone), fork: try await Self.products(of: package))
                note = Self.note(on: products.upstream.union(products.fork))
                found = try await both(clone, with: package, on: sides, named: "-products\(suffix)", modules: products, traits: Self.all, logs: logs)
            }
            guard let (theirs, ours) = found else { throw .process("no symbol graphs were written; see \(logs)") }
            sides.upstream.groups = Fleet::Fleet.Fork.Surface.groups(of: theirs, text: Self.text)
            sides.fork.groups = Fleet::Fleet.Fork.Surface.groups(of: ours, text: Self.text)
            let version = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in try Self.minimum(of: package, on: platform) }
            let judged = Self.judged(theirs, beside: ours, on: sides, at: version)
            let symbols = Swift.Set(theirs.flatMap { $0.symbols.filter { !$0.isSynthesized }.map(\.identifier) }).count
            return (judged.gaps, symbols, [judged.line, note], (.init(theirs.map(\.module)), .init(ours.map(\.module))))
        }

        private func both(
            _ clone: Swift.String,
            with package: Swift.String,
            on sides: (upstream: Fleet::Fleet.Fork.Surface.Side, fork: Fleet::Fleet.Fork.Surface.Side),
            named suffix: Swift.String,
            modules: Modules?,
            traits: [Swift.String],
            logs: Swift.String
        ) async throws(Fleet::Fleet.Error) -> Graphs? {
            guard
                let theirs = try await original(at: clone, named: "upstream\(suffix)", side: sides.upstream, modules: modules?.upstream, traits: traits, logs: logs),
                let ours = try await graphs(of: package, named: "fork\(suffix)", side: sides.fork, modules: modules?.fork, traits: traits, logs: logs)
            else { return nil }
            return (theirs, ours)
        }

        static func products(of directory: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.Set<Swift.String> {
            let described = try await Fleet.Application.Sweep.Lint.run(
                ["swift", "package", "--package-path", directory, "--scratch-path", "\(directory)/.build/described", "describe", "--type", "json"]
            )
            guard described.code == 0, let modules = Self.modules(described: described.out) else {
                throw .process("swift package describe named no products of \(directory)")
            }
            guard modules.other.isEmpty else {
                throw .process("the dump cannot read a C++ target, and a library product has modules that are not Swift: \(modules.other.joined(separator: ", "))")
            }
            return modules.swift
        }

        static func modules(described: Swift.String) -> (swift: Swift.Set<Swift.String>, other: [Swift.String])? {
            do throws(JSON.Error) {
                let package = try JSON.parse(described)
                guard let products = package["products"].array, let targets = package["targets"].array else { return nil }
                let named = Swift.Set(
                    products.filter { $0["type"]["library"].array != nil }.flatMap { $0["targets"].array?.map { Swift.String($0) } ?? [] }
                )
                var swift: Swift.Set<Swift.String> = []
                var other: [Swift.String] = []
                for target in targets where named.contains(Swift.String(target["name"])) {
                    if Swift.String(target["module_type"]) == "SwiftTarget" {
                        swift.insert(Swift.String(target["c99name"]))
                    } else {
                        other.append(Swift.String(target["c99name"]))
                    }
                }
                return (swift, other.sorted())
            } catch {
                return nil
            }
        }

        static func note(on modules: Swift.Set<Swift.String>) -> Swift.String {
            "the dump cannot read a C++ target of this package, so the modules of its library products are compared from a build "
                + "(\(modules.sorted().joined(separator: ", "))); its other targets, which no library product names, are not compared"
        }

        static func judged(
            _ theirs: [Compiler.Symbol.Graph],
            beside ours: [Compiler.Symbol.Graph],
            on sides: (upstream: Fleet::Fleet.Fork.Surface.Side, fork: Fleet::Fleet.Fork.Surface.Side),
            at version: Version::Version.Tools?
        ) -> (gaps: [Fleet::Fleet.Fork.Surface.Gap], line: Swift.String?) {
            guard let version else { return (Fleet::Fleet.Fork.Surface.gaps(upstream: theirs, fork: ours, sides: sides), nil) }
            let offered = Fleet::Fleet.Fork.Surface.Offered(of: theirs, beside: ours, at: version)
            return (Fleet::Fleet.Fork.Surface.gaps(upstream: offered.graphs, fork: ours, sides: sides), offered.line)
        }

        private func uncompared(
            _ subject: Fleet::Fleet.Fork.Oracle.Subject,
            of checkout: Swift.String,
            work: Swift.String,
            reason: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (lines: Swift.String, work: Swift.String, failed: Swift.Bool) {
            print(
                "rule codes fork surface: \(subject.repository)@\(subject.revision.description.prefix(12)) not compared on "
                    + "\(Fleet.Application.Compose.platformName): the original does not compile there (\(reason))"
            )
            let accepted = try await Fleet.Application.Fork.accepted(of: subject.repository, at: checkout, inventory: inventory)
            let unfinished = try await Fleet.Application.Fork.unfinished(accepted, of: subject, inventory: inventory, tool: "surface")
            return (unfinished.lines, work, unfinished.failed)
        }

        static func side(of directory: Swift.String, roots: [Swift.String]) throws(Fleet::Fleet.Error) -> Fleet::Fleet.Fork.Surface.Side {
            let manifest = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(directory)/Package.swift"))
            return Fleet::Fleet.Fork.Surface.Side(
                nonsending: manifest.contains("enableUpcomingFeature(\"NonisolatedNonsendingByDefault\")"),
                concise: Fleet::Fleet.Fork.Surface.Side.concise(manifest: manifest),
                roots: roots
            )
        }

        static func minimum(
            of package: Swift.String,
            on platform: Swift.String = Fleet.Application.Compose.platformName
        ) throws(Fleet::Fleet.Error) -> Version::Version.Tools? {
            guard platform == "macos" else { return nil }
            let member = try Fleet::Fleet.Composition.Member(checkout: File.Directory(try Fleet.Application.Compose.path(package)))
            return member.manifest.platforms?.first { $0.platform == .macOS }?.version
        }

        static func text(_ path: Swift.String) -> Swift.String? {
            do throws(Fleet::Fleet.Error) {
                return try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path(path))
            } catch {
                return nil
            }
        }

        static func entries(of directory: Swift.String) -> [Swift.String] {
            do throws(Fleet::Fleet.Error) {
                return try Fleet.Application.Sweep.Graph.entries(of: directory)
            } catch {
                return []
            }
        }

        static let extract = ["symbolgraph-extract", "-include-spi-symbols", "-minimum-access-level", "public", "-skip-synthesized-members"]

        static func sdk(in directory: File.Directory, logs: Swift.String) async throws(Fleet::Fleet.Error) -> [Swift.String] {
            #if os(macOS)
                func shown(_ question: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String {
                    let program = ["/usr/bin/xcrun", "--sdk", "macosx", question]
                    let log = "\(logs)/xcrun\(question).log"
                    let run = try await Fleet.Application.Compose().run(program, shown: program.joined(separator: " "), in: directory, log: log)
                    guard case .exited(code: 0) = run.status, let line = run.text.split(separator: "\n").last else {
                        throw .process("xcrun \(question) gave no answer; see \(log)")
                    }
                    return Swift.String(line)
                }
                #if arch(arm64)
                    let architecture = "arm64"
                #else
                    let architecture = "x86_64"
                #endif
                let sdk = try await shown("--show-sdk-path")
                let version = try await shown("--show-sdk-version")
                let platform = try await shown("--show-sdk-platform-path")
                return [
                    "-sdk", sdk, "-target", "\(architecture)-apple-macosx\(version)",
                    "-F", "\(platform)/Developer/Library/Frameworks", "-I", "\(platform)/Developer/usr/lib",
                ]
            #else
                return []
            #endif
        }

        static func products(in build: Swift.String) -> [Swift.String] {
            let products = "\(build)/out/Products"
            do throws(Fleet::Fleet.Error) {
                let entries = try Fleet.Application.Sweep.Graph.entries(of: products)
                return entries.filter { $0.hasPrefix("Debug") }.sorted().map { "\(products)/\($0)" }
            } catch {
                return ["\(build)/debug/Modules", "\(build)/debug"]
            }
        }

        static func packages(of directory: Swift.String, build: Swift.String) -> [Swift.String] {
            [directory] + Self.entries(of: "\(build)/checkouts").sorted().map { "\(build)/checkouts/\($0)" }
        }

        static func maps(of package: Swift.String) -> [Swift.String] {
            func entries(_ path: Swift.String) -> [Swift.String] {
                Self.entries(of: path).sorted().map { "\(path)/\($0)" }
            }
            return (entries("\(package)/Sources") + entries(package))
                .flatMap { entries($0) + entries("\($0)/include") }
                .filter { $0.hasSuffix("/module.modulemap") }
        }

        static func targets(of directory: Swift.String, build: Swift.String) async throws(Fleet::Fleet.Error) -> [Swift.String: [Swift.String]] {
            var targets: [Swift.String: [Swift.String]] = [:]
            for package in Self.packages(of: directory, build: build) where !Self.maps(of: package).isEmpty {
                let described = try await Fleet.Application.Sweep.Lint.run(
                    ["swift", "package", "--package-path", package, "--scratch-path", "\(build)/described", "describe", "--type", "json"]
                )
                if described.code == 0 { targets[package] = Self.paths(described: described.out) }
            }
            return targets
        }

        static func paths(described: Swift.String) -> [Swift.String]? {
            do throws(JSON.Error) {
                return try JSON.parse(described)["targets"].array?.map { Swift.String($0["path"]) }
            } catch {
                return nil
            }
        }

        static func clang(of directory: Swift.String, build: Swift.String, targets: [Swift.String: [Swift.String]]) -> [Swift.String] {
            var maps = Self.packages(of: directory, build: build).flatMap { package in
                Self.maps(of: package).filter { map in
                    guard let paths = targets[package] else { return true }
                    return paths.contains { ["", "."].contains($0) || map.hasPrefix("\(package)/\($0)/") }
                }
            }
            let includes = maps.map { Swift.String($0.dropLast("/module.modulemap".count)) }
            let intermediates = "\(build)/out/Intermediates.noindex"
            for generated in Self.entries(of: intermediates).sorted() where generated.hasPrefix("GeneratedModuleMaps") {
                maps += Self.entries(of: "\(intermediates)/\(generated)").sorted()
                    .filter { $0.hasSuffix(".modulemap") }
                    .map { "\(intermediates)/\(generated)/\($0)" }
            }
            return maps.flatMap { ["-Xcc", "-fmodule-map-file=\($0)"] } + includes.flatMap { ["-Xcc", "-I\($0)"] }
        }

        private func original(
            at clone: Swift.String,
            named name: Swift.String,
            side: Fleet::Fleet.Fork.Surface.Side,
            modules: Swift.Set<Swift.String>?,
            traits: [Swift.String],
            logs: Swift.String
        ) async throws(Fleet::Fleet.Error) -> [Compiler.Symbol.Graph]? {
            var pins = try Fleet.Application.Fork.Pins(of: clone)
            do throws(Fleet::Fleet.Error) {
                return try await graphs(of: clone, named: name, side: side, modules: modules, traits: traits, logs: logs)
            } catch {
                guard pins == .kept else { throw error }
                pins.remove(from: clone, after: "\(error)")
                let logs = "\(logs)/unpinned"
                try Fleet.Application.Compose.make(logs)
                return try await graphs(of: clone, named: name, side: side, modules: modules, traits: traits, logs: logs)
            }
        }

        private func graphs(
            of directory: Swift.String,
            named name: Swift.String,
            side: Fleet::Fleet.Fork.Surface.Side,
            modules: Swift.Set<Swift.String>?,
            traits: [Swift.String],
            logs: Swift.String
        ) async throws(Fleet::Fleet.Error) -> [Compiler.Symbol.Graph]? {
            var dumped: [Compiler.Symbol.Graph] = []
            if modules == nil {
                guard let written = try await graphs(of: directory, named: name, logs: logs) else { return nil }
                dumped = written
            } else {
                try await build(directory, named: name, traits: traits, logs: logs)
            }
            let written = "\(logs)/\(name)-spi"
            try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in try Fleet.Application.Compose.make(written) }
            let products = Self.products(in: "\(directory)/.build")
            let build = "\(directory)/.build"
            let targets = try await Self.targets(of: directory, build: build)
            let includes = products.flatMap { ["-I", $0] } + Self.clang(of: directory, build: build, targets: targets)
            let importable = Swift.Set(products.flatMap { Self.entries(of: $0) })
            let sdk = try await Self.sdk(in: File.Directory(try Fleet.Application.Compose.path(directory)), logs: logs)
            func extract(_ module: Swift.String, into output: Swift.String) async throws(Fleet::Fleet.Error) {
                let log = "\(logs)/\(name)-spi-\(module).log"
                let run = try await Fleet.Application.Compose().swift(
                    Self.extract + ["-module-name", module, "-output-dir", output] + sdk + includes,
                    in: File.Directory(try Fleet.Application.Compose.path(directory)),
                    log: log,
                    timeout: .seconds(600)
                )
                guard case .exited(code: 0) = run.status else {
                    let cause = Fleet::Fleet.Fork.Surface.cause(in: run.text, ended: "\(run.status)")
                    throw .process("the compiler wrote no SPI symbol graph of the \(name)'s \(module) (\(cause)); see \(log)")
                }
            }
            let own = (modules ?? .init(dumped.map(\.module))).filter { importable.contains("\($0).swiftmodule") }
            for module in own.sorted() {
                try await extract(module, into: written)
            }
            let extracted = try await Self.read(written)
            if modules != nil { dumped = Fleet::Fleet.Fork.Surface.open(of: extracted) }
            let homes = Fleet::Fleet.Fork.Surface.homes(of: dumped).filter { importable.contains("\($0).swiftmodule") }
            let others = "\(logs)/\(name)-homes"
            try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in try Fleet.Application.Compose.make(others) }
            for module in homes.subtracting(own).sorted() {
                try await extract(module, into: others)
            }
            let read = try await Self.read(others)
            let found = (extracted + read).filter { homes.contains($0.module) }
            dumped = Fleet::Fleet.Fork.Surface.completed(dumped, from: Fleet::Fleet.Fork.Surface.open(of: found))
            return dumped + Fleet::Fleet.Fork.Surface.spi(of: extracted, on: side)
        }

        private func build(
            _ directory: Swift.String,
            named name: Swift.String,
            traits: [Swift.String],
            logs: Swift.String
        ) async throws(Fleet::Fleet.Error) {
            let log = "\(logs)/\(name).log"
            let hasTraits = try await Fleet.Application.Fork.declares(directory)
            let run = try await Fleet.Application.Compose().rerunning(
                ["build"] + (hasTraits ? traits : []),
                in: File.Directory(try Fleet.Application.Compose.path(directory)),
                log: log,
                timeout: .seconds(3600)
            )
            guard case .exited(code: 0) = run.status else {
                let cause = Fleet::Fleet.Fork.Surface.cause(in: run.text, ended: "\(run.status)")
                throw .process("the \(name) does not build (\(cause)); see \(log)")
            }
        }

        private func graphs(
            of directory: Swift.String,
            named name: Swift.String,
            logs: Swift.String
        ) async throws(Fleet::Fleet.Error) -> [Compiler.Symbol.Graph]? {
            let log = "\(logs)/\(name).log"
            let run = try await Fleet.Application.Compose().rerunning(
                ["package"] + Self.dump,
                in: File.Directory(try Fleet.Application.Compose.path(directory)),
                log: log,
                timeout: .seconds(3600)
            )
            Fleet.Application.Fork.tell(run.text)
            guard case .exited(code: 0) = run.status else {
                if run.text.contains(Self.extraction) { return nil }
                let cause = Fleet::Fleet.Fork.Surface.cause(in: run.text, ended: "\(run.status)")
                throw .process("the compiler wrote no symbol graphs of the \(name) (\(cause)); see \(log)")
            }
            let marker = "Files written to "
            guard let line = run.text.split(separator: "\n").last(where: { $0.hasPrefix(marker) }) else {
                throw .process("the output of the \(name)'s dump names no directory; see \(log)")
            }
            let written = Swift.String(line.dropFirst(marker.count))
            let graphs = try await Self.read(written)
            Fleet.Application.Sweep.remove(written)
            return graphs
        }

        static func read(_ written: Swift.String) async throws(Fleet::Fleet.Error) -> [Compiler.Symbol.Graph] {
            try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                var graphs: [Compiler.Symbol.Graph] = []
                for entry in try Fleet.Application.Sweep.Graph.entries(of: written).sorted() where entry.hasSuffix(".symbols.json") {
                    let text = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path("\(written)/\(entry)"))
                    do throws(Compiler.Symbol.Graph.Error) {
                        graphs.append(try Compiler.Symbol.Graph(parsing: Swift.Array(text.utf8)))
                    } catch {
                        throw .process("cannot read the symbol graph \(written)/\(entry): \(error)")
                    }
                }
                return graphs
            }
        }
    }
#endif
