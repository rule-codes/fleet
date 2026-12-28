#if Command
    import File_System
    import Product_Macro
    import Fleet
    import Fleet_Fork
    import Fleet_Sweep

    extension Fleet.Application.Fork.Oracle {
        @Memberwise
        struct Untouched: Sendable {
            let upstream: Swift.String
            let version: Swift.String
            let checkout: Swift.String
            let targets: [Swift.String]
            let folders: Swift.Set<Swift.String>
            let directory: Swift.String
            let logs: Swift.String
            let silence: Swift.Int
            var traits: [Swift.String] = []
            var isLaid: Swift.Bool = false
            var pins: Fleet.Application.Fork.Pins = .absent
            var isStopped: Swift.Bool = false
            var aside: [Swift.String]? = nil
            var wholes: [Whole] = []
        }
    }

    extension Fleet.Application.Fork.Oracle.Untouched {
        typealias Oracle = Fleet.Application.Fork.Oracle

        private mutating func lay() async throws(Fleet::Fleet.Error) {
            guard !isLaid else { return }
            let (upstream, version, directory) = (upstream, version, directory)
            let isBare = try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in
                try Oracle.lay(upstream, at: version, to: directory).isEmpty
            }
            if isBare { try await Oracle.adopt(targets, of: checkout, into: directory) }
            try await Oracle.enable(traits, in: directory)
            if pins == .removed {
                Fleet.Application.Sweep.remove("\(directory)/\(Fleet.Application.Fork.Pins.file)")
            } else {
                pins = try .init(of: directory)
            }
            isLaid = true
        }

        private mutating func unpin(after failure: Swift.String) async throws(Fleet::Fleet.Error) {
            pins.remove(from: directory, after: failure)
            isLaid = false
            try await lay()
        }

        mutating func uncompiled() async throws(Fleet::Fleet.Error) -> Swift.String? {
            try await lay()
            var failure = try await Fleet.Application.Fork.failure(of: directory, log: "\(logs)/original.log")
            if let first = failure, pins == .kept {
                try await unpin(after: Fleet::Fleet.Fork.Surface.cause(in: first))
                failure = try await Fleet.Application.Fork.failure(of: directory, log: "\(logs)/original-unpinned.log")
            }
            let reason = failure.flatMap { Fleet::Fleet.Fork.Oracle.Original.uncompiled(in: $0, under: directory) }
            if reason != nil { isStopped = true }
            return reason
        }

        mutating func uncompiledTests() async -> [Swift.String]? {
            if isStopped { return nil }
            if let aside { return aside }
            do throws(Fleet::Fleet.Error) {
                try await lay()
                do throws(Fleet::Fleet.Error) {
                    aside = try await compiled(log: "\(logs)/original-build")
                } catch {
                    guard pins == .kept else { throw error }
                    try await unpin(after: "\(error)")
                    aside = try await compiled(log: "\(logs)/original-unpinned-build")
                }
            } catch {
                stop(error)
            }
            return aside
        }

        private func compiled(log: Swift.String) async throws(Fleet::Fleet.Error) -> [Swift.String] {
            try await Oracle.compile(
                File.Directory(try Fleet.Application.Compose.path(directory)),
                at: directory,
                roots: [directory: ""],
                tests: folders,
                replacements: checkout,
                log: log
            ).aside.map(\.file)
        }

        mutating func failing() async -> Swift.Set<Swift.String>? {
            guard await uncompiledTests() != nil else { return nil }
            do throws(Fleet::Fleet.Error) {
                let tested = try await Oracle.Tested(
                    in: File.Directory(try Fleet.Application.Compose.path(directory)),
                    report: "\(logs)/original-1",
                    logs: "\(logs)/original-",
                    silence: silence
                )
                wholes = [tested.whole]
                return Swift.Set(tested.failures.map { "\($0.suite).\($0.name)" })
            } catch {
                stop(error)
                return nil
            }
        }

        mutating func whole(after held: inout Swift.ArraySlice<Oracle.Whole>) async -> Oracle.Whole? {
            guard await uncompiledTests() != nil else { return nil }
            if let whole = held.popFirst() { return whole }
            let name = "\(logs)/original-\(wholes.count + 1)"
            do throws(Fleet::Fleet.Error) {
                let whole = try await Oracle.Whole(
                    in: File.Directory(try Fleet.Application.Compose.path(directory)),
                    report: name,
                    log: "\(name).log",
                    silence: silence
                )
                wholes.append(whole)
                return whole
            } catch {
                stop(error)
                return nil
            }
        }

        mutating func hangs() async -> Swift.Bool {
            var held = Swift.ArraySlice(wholes)
            for _ in Fleet::Fleet.Fork.Oracle.Load.tries {
                guard let whole = await whole(after: &held) else { return false }
                if whole.hung != nil { return true }
            }
            return false
        }

        private mutating func stop(_ error: Fleet::Fleet.Error) {
            print("the original's tests do not run on \(Fleet.Application.Compose.platformName), so the fork is judged without them: \(error)")
            isStopped = true
        }
    }
#endif
