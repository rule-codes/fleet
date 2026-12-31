#if Command
    import File_System
    import Package_Manager
    import Package_Manager_Model
    import Process
    package import Fleet
    import Fleet_Composition
    import Sweep

    extension Fleet.Application.Compose {
        struct Build {
            var composition: Fleet::Fleet.Composition?
            var verdicts: [Verdict] = []
            var removed: Swift.Set<Swift.String> = []
            var untested: Swift.Set<Swift.String> = []
            var runs = 0
            var weights: [Fleet::Fleet.Composition.Weight] = []
            var counted: Swift.Set<Swift.String> = []
            var finished = false
            var crashes: [Swift.String: Swift.String] = [:]
        }

        func building(
            _ members: [Fleet::Fleet.Composition.Member],
            in directory: File.Directory,
            logs: Swift.String
        ) async throws(Fleet::Fleet.Error) -> Build {
            var build = Build()
            let rounds = Swift.max(self.rounds ?? 16, 1)
            var layered = false
            if weighed { _ = await weights(in: directory, into: &build) }
            if traced { Fleet.Application.Sweep.remove(Self.traces(in: directory)) }
            for round in 1...rounds {
                let kept = build.kept(members)
                guard !kept.isEmpty else { return build }
                let composition = try Fleet::Fleet.Composition(
                    kept,
                    traits: defaults ? .defaults : .declared,
                    deprecations: lenient ? .warnings : .stated,
                    testing: try await Self.testing()
                )
                for departure in composition.departures {
                    build.removed.insert("\(departure.member)")
                    build.say(departure.member, departure.state, departure.detail)
                }
                try await Self.blocking { () throws(Fleet::Fleet.Error) in
                    try composition.write(into: directory)
                }
                let resolution = try await rerunning(
                    ["package", "resolve"],
                    in: directory,
                    log: "\(logs)/resolve-\(round).log"
                )
                guard resolution.status == .exited(code: 0) else {
                    if build.undeclare(in: resolution.text, among: composition.members) { continue }
                    if try await own(["package", "resolve"], failing: resolution.text, of: composition, into: &build, in: directory, logs: logs) { continue }
                    if build.refuse(in: resolution.text, among: composition.members) { continue }
                    if build.part(in: resolution.text, among: composition.members) { continue }
                    let cause = Self.cause(of: resolution.text, ended: resolution.status)
                    for member in composition.members {
                        build.say(member.name, .notrun, "the package did not resolve: \(cause)")
                    }
                    return build
                }
                let manifests = try await Self.blocking { () throws(Fleet::Fleet.Error) in
                    try Self.refuse(fetched: directory, naming: composition.members)
                    return try Self.manifests(fetched: directory)
                }
                let addresses = composition.members.flatMap(\.addresses).map { "\"\($0)\"" }
                if build.part(beside: manifests + addresses, among: composition.members) { continue }
                let whole = try await staged(composition, round: round, into: &build, in: directory, logs: logs)
                print(
                    "round \(round): \(composition.members.count) packages, the build ended with \(whole.status)"
                )
                if whole.status == .exited(code: 0) {
                    build.composition = composition
                    if !defaults && !xcodebuild { try await every(composition, into: &build, in: directory, logs: logs) }
                    return build
                }
                let failures = composition.failures(in: whole.text, root: "\(directory.path)")
                guard !failures.isEmpty else {
                    let tests = ["build", "--build-tests"] + configurationArguments + jobsArguments
                    if try await own(tests, failing: whole.text, of: composition, into: &build, in: directory, logs: logs) { continue }
                    if build.refuse(in: whole.text, among: composition.members) { continue }
                    if build.part(in: whole.text, among: composition.members) { continue }
                    let reason: Swift.String =
                        if whole.status == .signaled(signal: 9) {
                            "the build was killed (round \(round)); it may have run out of memory"
                        } else {
                            "the build failed without an error in a repository's files: \(Self.cause(of: whole.text, ended: whole.status))"
                        }
                    for member in composition.members { build.say(member.name, .notrun, reason) }
                    return build
                }
                if build.crashed(first: failures) {
                    print("the compiler crashed; the build runs once more")
                    continue
                }
                build.absorb(failures, among: composition.members)
                if xcodebuild {
                    let projects = composition.members.reduce(into: [:]) { $0["\($1.manifest.name)"] = $1 }
                    for (project, command) in Self.failedCommands(in: whole.text) {
                        guard let member = projects[project],
                            !build.removed.contains("\(member.name)"), !build.untested.contains("\(member.name)")
                        else { continue }
                        build.say(member.name, .red, "a build command fails: \(command)")
                        build.remove(
                            member.name,
                            among: composition.members,
                            because: "it depends on \(member.name), whose build fails"
                        )
                    }
                    build.finished = true
                    return build
                }
                guard !layered, round >= 3 else { continue }
                layered = true
                try await alone(composition, into: &build, in: directory, logs: logs)
            }
            for member in build.kept(members) {
                build.say(member.name, .notrun, "the build did not succeed in \(rounds) rounds")
            }
            return build
        }

        private func every(
            _ composition: Fleet::Fleet.Composition,
            into build: inout Build,
            in directory: File.Directory,
            logs: Swift.String
        ) async throws(Fleet::Fleet.Error) {
            for member in composition.members where member.forked && member.traited && !member.optional.isEmpty {
                let package = File.Directory(try Self.path("\(directory.path)/\(Fleet::Fleet.Composition.packages)/\(member.name)"))
                for product in member.manifest.products {
                    guard case .library = product.kind else { continue }
                    build.runs += 1
                    let run = try await rerunning(
                        ["build", "--enable-all-traits", "--product", "\(product.name)", "--scratch-path", "\(directory.path)/every-trait/\(member.name)"]
                            + configurationArguments + jobsArguments + tracing(build.runs, in: directory),
                        in: package,
                        log: "\(logs)/every-trait-\(member.name).log"
                    )
                    guard run.status != .exited(code: 0) else { continue }
                    let error = Self.first(error: run.text) ?? "\(run.status)"
                    build.say(member.name, .red, "its product \(product.name) does not build with every trait on: \(error)")
                    break
                }
            }
        }

        private func alone(
            _ composition: Fleet::Fleet.Composition,
            into build: inout Build,
            in directory: File.Directory,
            logs: Swift.String
        ) async throws(Fleet::Fleet.Error) {
            let members = composition.members
            let named = Self.named(members)
            for layer in Fleet::Fleet.Composition.layers(of: members) {
                for member in layer.compactMap({ named[$0] }) where !build.removed.contains("\(member.name)") {
                    let name = member.name
                    var products: ArraySlice<(name: Package.Product.Name, tests: Swift.Bool)> = []
                    if !member.tests.isEmpty && !build.untested.contains("\(name)") {
                        products.append((member.products.tests, true))
                    } else if member.hasSources {
                        products.append((member.products.sources, false))
                    }
                    products += (member.executables + member.libraries).map { ($0, false) }
                    var tries: Swift.UInt = 0
                    while !build.removed.contains("\(name)"), let product = products.popFirst() {
                        tries += 1
                        let log = "\(logs)/alone-\(name)-\(tries).log"
                        let run = try await built(["--product", "\(product.name)"], into: &build, in: directory, log: log)
                        guard run.status != .exited(code: 0) else { continue }
                        let failures = composition.failures(in: run.text, root: "\(directory.path)")
                        if build.crashed(first: failures) {
                            products = [product] + products
                            continue
                        }
                        let error = Self.first(error: run.text) ?? "\(run.status)"
                        if !failures.isEmpty {
                            build.absorb(failures, among: members)
                            if build.untested.contains("\(name)") && member.hasSources
                                && !build.removed.contains("\(name)")
                            {
                                products = [(member.products.sources, false)] + products
                            }
                        } else if product.tests && member.hasSources {
                            build.untested.insert("\(name)")
                            build.say(name, .red, "its tests do not build: \(error)")
                            products = [(member.products.sources, false)] + products
                        } else {
                            build.say(name, .red, "its product \(product.name) does not build: \(error)")
                            build.remove(
                                name,
                                among: members,
                                because: "it depends on \(name), whose product \(product.name) does not build"
                            )
                        }
                    }
                }
                print("layer of \(layer.count) built alone; \(build.removed.count) packages left out so far")
            }
        }

        private func staged(
            _ composition: Fleet::Fleet.Composition,
            round: Swift.Int,
            into build: inout Build,
            in directory: File.Directory,
            logs: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (status: Process.Status, text: Swift.String) {
            if !xcodebuild {
                let targets = composition.stages.map(\.target) + composition.heavy.map(\.suite)
                for (index, target) in targets.enumerated() {
                    let log = "\(logs)/\(Log(round: round, stage: index + 1).name)"
                    let run = try await built(["--target", "\(target)"], into: &build, in: directory, log: log)
                    guard run.status == .exited(code: 0) else { return run }
                }
            }
            return try await built(["--build-tests"], into: &build, in: directory, log: "\(logs)/\(Log(round: round).name)")
        }

        private func own(
            _ command: [Swift.String],
            failing text: Swift.String,
            of composition: Fleet::Fleet.Composition,
            into build: inout Build,
            in directory: File.Directory,
            logs: Swift.String
        ) async throws(Fleet::Fleet.Error) -> Swift.Bool {
            var found = false
            for suspect in composition.suspects(in: text) where !build.removed.contains("\(suspect.member.name)") {
                let member = suspect.member
                let folder = "\(directory.path)/own/\(member.name)"
                let apart = File.Directory(try Fleet.Application.Compose.path(folder))
                Fleet.Application.Sweep.remove(folder)
                let alone = try await rerunning(
                    command + (defaults || !member.traited ? [] : ["--enable-all-traits"]),
                    in: try member.unpinned(at: apart),
                    log: "\(logs)/own-\(member.name).log",
                    timeout: .seconds(600)
                )
                guard case .exited(let code) = alone.status, code != 0,
                    Fleet::Fleet.Composition.Log.plain(alone.text).split(separator: "\n").contains(suspect.line[...])
                else { continue }
                build.say(member.name, .red, "its own manifest does not build: \(suspect.line)")
                build.remove(member.name, among: composition.members, because: "it depends on \(member.name), whose own manifest does not build")
                found = true
            }
            return found
        }

        private func built(
            _ part: [Swift.String],
            into build: inout Build,
            in directory: File.Directory,
            log: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (status: Process.Status, text: Swift.String) {
            build.runs += 1
            let run =
                try await xcodebuild
                ? self.xcode(in: directory, log: log)
                : rerunning(
                    ["build"] + part + configurationArguments + jobsArguments + weighing(in: directory) + tracing(build.runs, in: directory),
                    in: directory,
                    log: log
                )
            if weighed { build.weigh(await weights(in: directory, into: &build)) }
            return run
        }

        static func named(_ members: [Fleet::Fleet.Composition.Member]) -> [Package.Name: Fleet::Fleet.Composition.Member] {
            members.reduce(into: [:]) { $0[$1.name] = $1 }
        }

        private func weighing(in directory: File.Directory) -> [Swift.String] {
            weighed ? ["-Xswiftc", "-stats-output-dir", "-Xswiftc", Self.statistics(in: directory)] : []
        }

        private static func statistics(in directory: File.Directory) -> Swift.String { "\(directory.path)/statistics" }

        private static func traces(in directory: File.Directory) -> Swift.String { "\(directory.path)/traces" }

        private func tracing(_ run: Swift.Int, in directory: File.Directory) -> [Swift.String] {
            guard traced else { return [] }
            let file = "\(Self.traces(in: directory))/trace-\(run).events"
            do throws(Fleet::Fleet.Error) {
                try Self.make(Self.traces(in: directory))
                try Self.write("", at: file)
                return ["--experimental-trace-events-file", file]
            } catch {
                print("the trace of build \(run) is left out: \(error)")
                return []
            }
        }

        private func weights(in directory: File.Directory, into build: inout Build) async -> [Fleet::Fleet.Composition.Weight] {
            Self.measured(in: Self.statistics(in: directory), counted: &build.counted)
        }

        static func measured(in folder: Swift.String, counted: inout Swift.Set<Swift.String>) -> [Fleet::Fleet.Composition.Weight] {
            var texts: [Swift.String] = []
            do {
                try Self.make(folder)
                for name in try Fleet.Application.Sweep.Graph.entries(of: folder) where name.hasSuffix(".json") && !counted.contains(name) {
                    do {
                        texts.append(try Fleet::Fleet.Composition.text(at: try Self.path("\(folder)/\(name)")))
                        counted.insert(name)
                    } catch {
                        print("the weights of \(name) are left out: \(error)")
                    }
                }
            } catch {
                print("the weights of this round are left out: \(error)")
            }
            return Fleet::Fleet.Composition.Weight.all(in: texts)
        }

        private func xcode(
            in directory: File.Directory,
            log: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (status: Process.Status, text: Swift.String) {
            let name = "\(directory.path)".split(separator: "/").suffix(1).joined()
            var result = try await xcode(scheme: "\(name)-Package", in: directory, log: log)
            if result.text.contains("does not contain a scheme named") {
                result = try await xcode(scheme: name, in: directory, log: log)
            }
            return result
        }

        private func xcode(
            scheme: Swift.String,
            in directory: File.Directory,
            log: Swift.String
        ) async throws(Fleet::Fleet.Error) -> (status: Process.Status, text: Swift.String) {
            let arguments = [
                "-scheme", scheme,
                "-destination", "platform=macOS",
                "-configuration", configuration == "release" ? "Release" : "Debug",
                "-derivedDataPath", "\(directory.path)/.xcodebuild",
                "-skipMacroValidation", "-skipPackagePluginValidation",
                "build-for-testing",
            ]
            return try await run(
                ["xcodebuild"] + arguments,
                shown: "xcodebuild \(arguments.joined(separator: " "))",
                in: directory,
                log: log
            )
        }

        static func failedCommands(
            in text: Swift.String
        ) -> [(
            project: Swift.String, command: Swift.String
        )] {
            var found: [(project: Swift.String, command: Swift.String)] = []
            var listing = false
            for line in Fleet::Fleet.Composition.Log.plain(text).split(
                separator: "\n",
                omittingEmptySubsequences: false
            ) {
                if line.hasPrefix("The following build commands failed:") {
                    listing = true
                    continue
                }
                guard listing else { continue }
                guard line.hasPrefix("\t") else { break }
                let parts = line.split(separator: " from project '", omittingEmptySubsequences: false)
                guard parts.count > 1, let named = parts.last, named.hasSuffix("')") else { continue }
                let project = Swift.String(named.dropLast(2))
                guard !found.contains(where: { $0.project == project }) else { continue }
                found.append((project, Swift.String(line.drop { $0 == "\t" || $0 == " " })))
            }
            return found
        }

        static let refused = "its manifest is refused"

        static let apart = "it cannot stand in one graph with the packages beside it"

        static func manifests(fetched directory: File.Directory) throws(Fleet::Fleet.Error) -> [Swift.String] {
            let root = "\(directory.path)/.build/checkouts"
            guard File(try path(root)).stat.isDirectory else { return [] }
            var texts: [Swift.String] = []
            for name in try Fleet.Application.Sweep.Graph.entries(of: root) {
                let file = try path("\(root)/\(name)/Package.swift")
                if File(file).stat.isFile { texts.append(try Fleet::Fleet.Composition.text(at: file)) }
            }
            return texts
        }

        static func cause(of text: Swift.String, ended status: Process.Status) -> Swift.String {
            first(error: text) ?? "\(status); \(Fleet::Fleet.Composition.Log.quoted(text))"
        }

        static func first(error text: Swift.String) -> Swift.String? {
            Fleet::Fleet.Composition.Log.plain(text).split(separator: "\n").first {
                $0.contains("error:")
            }.map(Swift.String.init)
        }
    }

    extension Fleet.Application.Compose.Build {
        mutating func say(
            _ member: Package.Name,
            _ state: Fleet::Fleet.Composition.Result.State,
            _ detail: Swift.String
        ) {
            guard !verdicts.contains(where: { $0.member == member }) else { return }
            verdicts.append(.init(member: member, state: state, detail: detail))
        }

        mutating func refuse(in text: Swift.String, among members: [Fleet::Fleet.Composition.Member]) -> Swift.Bool {
            var refused = false
            for line in Fleet::Fleet.Composition.Log.plain(text).split(separator: "\n") {
                guard let mark = line.firstRange(of: "error: '") else { continue }
                let rest = line[mark.upperBound...]
                guard let quote = rest.firstRange(of: "': ") else { continue }
                let named = rest[..<quote.lowerBound].lowercased()
                guard let member = members.first(where: { "\($0.name)".lowercased() == named }), !removed.contains("\(member.name)") else {
                    continue
                }
                say(member.name, .notrun, "\(Fleet.Application.Compose.refused): \(rest[quote.upperBound...])")
                remove(member.name, among: members, because: "it depends on \(member.name), whose manifest is refused")
                refused = true
            }
            return refused
        }

        mutating func undeclare(in text: Swift.String, among members: [Fleet::Fleet.Composition.Member]) -> Swift.Bool {
            var left = false
            for (package, reason) in Fleet::Fleet.Composition.Log.undeclared(in: text) {
                guard let member = members.first(where: { "\($0.name)".lowercased() == package }), !removed.contains("\(member.name)") else { continue }
                say(member.name, .red, "it asks for a trait that is not there: \(reason)")
                remove(member.name, among: members, because: "it depends on \(member.name), which asks for a trait that is not there")
                left = true
            }
            return left
        }

        mutating func part(in text: Swift.String, among members: [Fleet::Fleet.Composition.Member]) -> Swift.Bool {
            let errors = Fleet::Fleet.Composition.Log.plain(text).split(separator: "\n").filter { $0.contains("error: ") }
            return part(members, because: errors.first.map(Swift.String.init) ?? "") { name in errors.contains { $0.lowercased().contains("'\(name)'") } }
        }

        mutating func part(beside manifests: [Swift.String], among members: [Fleet::Fleet.Composition.Member]) -> Swift.Bool {
            let named = manifests.flatMap { Sweep::Sweep.Manifests.repositories(namedIn: $0) }.map { $0.lowercased() }
            let outside = named.filter { address in !Fleet.organizations.contains { address.hasPrefix("\($0)/") } }
            let originals = outside.reduce(into: Swift.Set<Swift.String>()) { $0.formUnion(Fleet::Fleet.Composition.Plan.Division.twins(at: $1)) }
            return part(members, because: "another package takes its original", where: originals.contains)
        }

        private mutating func part(
            _ members: [Fleet::Fleet.Composition.Member],
            because reason: Swift.String,
            where isApart: (Swift.String) -> Swift.Bool
        ) -> Swift.Bool {
            let tested = members.filter(\.tested)
            var leaving = tested.filter { $0.forked && isApart("\($0.name)".lowercased()) }
            if leaving.count == tested.count { leaving = Swift.Array(leaving.dropFirst()) }
            for member in leaving {
                say(member.name, .notrun, "\(Fleet.Application.Compose.apart): \(reason)")
                remove(member.name, among: members, because: "it depends on \(member.name), which is built apart")
            }
            return !leaving.isEmpty
        }

        mutating func crashed(first failures: [Fleet::Fleet.Composition.Failure]) -> Swift.Bool {
            let new = failures.filter { $0.isCrash && crashes["\($0.member)"] == nil }
            for failure in new { crashes["\(failure.member)"] = failure.message }
            return !new.isEmpty
        }

        mutating func weigh(_ newer: [Fleet::Fleet.Composition.Weight]) {
            let modules = Swift.Set(newer.map(\.module))
            weights = (weights.filter { !modules.contains($0.module) } + newer).sorted { $0.module < $1.module }
        }

        mutating func absorb(
            _ failures: [Fleet::Fleet.Composition.Failure],
            among members: [Fleet::Fleet.Composition.Member]
        ) {
            var leaving: [Package.Name] = []
            func unresolved(_ failure: Fleet::Fleet.Composition.Failure) -> Swift.Bool {
                failure.message.lowercased().contains("unable to resolve module dependency")
            }
            let first = failures.filter { !unresolved($0) }
            let then = failures.filter(unresolved)
            let named = Fleet.Application.Compose.named(members)
            for failure in first + then {
                guard let member = named[failure.member] else { continue }
                if unresolved(failure),
                    leaving.contains(where: { leaving in
                        Fleet::Fleet.Composition.dependents(of: [leaving], among: members).contains(
                            member.name
                        )
                    })
                {
                    continue
                }
                if failure.inTests && member.tested && !untested.contains("\(member.name)") {
                    untested.insert("\(member.name)")
                    say(member.name, .red, "its tests do not compile: \(failure.message)")
                } else {
                    say(member.name, .red, "its sources do not compile: \(failure.message)")
                    leaving.append(member.name)
                }
            }
            for name in leaving {
                remove(name, among: members, because: "it depends on \(name), whose sources do not compile")
            }
        }

        mutating func remove(
            _ name: Package.Name,
            among members: [Fleet::Fleet.Composition.Member],
            because reason: Swift.String
        ) {
            removed.insert("\(name)")
            for dependent in Fleet::Fleet.Composition.dependents(of: [name], among: members) {
                removed.insert("\(dependent)")
                say(dependent, .notbuilt, reason)
            }
        }

        func kept(
            _ members: [Fleet::Fleet.Composition.Member]
        ) -> [Fleet::Fleet.Composition
            .Member]
        {
            members.filter { !removed.contains("\($0.name)") }.map { member in
                var member = member
                if untested.contains("\(member.name)") { member.tested = false }
                return member
            }
        }
    }
#endif
