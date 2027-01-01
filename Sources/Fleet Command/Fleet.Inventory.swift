#if Command
    import Process
    import Fleet
    import Fleet_Composition

    extension Fleet.Inventory {
        static let help: Swift.String =
            "A local copy of rule.codes' inventory (default: fetched from \(Fleet.Inventory.location), each library "
            + "under the class census computed at \(Fleet.Inventory.catalogue))."

        static let attempts: Swift.Int = waits.count + 1

        static let waits: [Swift.UInt8] = [5, 10, 15]

        static func obtain(
            _ path: Swift.String,
            waits: [Swift.UInt8] = Self.waits,
            clock: some Swift.Clock<Swift.Duration> = Swift.ContinuousClock()
        ) async throws(Fleet.Error) -> Self {
            try Self(Swift.Array(try await text(path, waits: waits, clock: clock).utf8))
        }

        static func text(
            _ path: Swift.String,
            waits: [Swift.UInt8] = Self.waits,
            clock: some Swift.Clock<Swift.Duration> = Swift.ContinuousClock()
        ) async throws(Fleet.Error) -> Swift.String {
            let placement = try await text(path, from: location, as: "rule.codes' inventory", option: "--inventory", waits: waits, clock: clock)
            guard path.isEmpty else { return placement }
            let classes = try await text("", from: catalogue, as: "census's catalogue of classes", option: "--inventory", waits: waits, clock: clock)
            return try computed(Swift.Array(placement.utf8), by: Swift.Array(classes.utf8))
        }

        static func text(
            _ path: Swift.String,
            from location: Swift.String,
            as subject: Swift.String,
            option: Swift.String,
            waits: [Swift.UInt8] = Self.waits,
            clock: some Swift.Clock<Swift.Duration> = Swift.ContinuousClock()
        ) async throws(Fleet.Error) -> Swift.String {
            guard path.isEmpty else {
                return try await Fleet.Application.Compose.blocking { () throws(Fleet.Error) in
                    try Fleet.Composition.text(at: try Fleet.Application.Compose.path(path))
                }
            }
            return try await Self.retrying(subject, from: location, option: option, waits: waits, clock: clock) { () async throws(Fleet.Error) in
                try await Fleet.Application.Compose.blocking { () throws(Fleet.Error) in try Self.attempt(location) }
            }
        }

        static func attempt(
            _ location: Swift.String,
            writing trailer: Swift.String? = nil,
            options: Swift.String? = nil
        ) throws(Fleet.Error) -> (text: Swift.String?, said: Swift.String, again: Swift.Bool) {
            let output: Process.Output
            do throws(Process.Error) {
                output = try Process.Spawn.run(
                    .init(
                        executable: "curl",
                        arguments: ["--fail", "--silent", "--show-error", "--location", "--max-time", "60"] + (trailer.map { ["--write-out", $0] } ?? []) + (options == nil ? [] : ["--config", "-"])
                            + [location],
                        stdin: options.map { .bytes(Swift.Array($0.utf8)) } ?? .inherit,
                        stdout: .pipe,
                        stderr: .pipe
                    )
                )
            } catch {
                throw .process("cannot run curl: \(error)")
            }
            guard case .exited(let status) = output.status else {
                return (nil, "curl ended \(output.status)", false)
            }
            guard status != 0 else { return (output.output, "", false) }
            let said = output.error
                .split(whereSeparator: \.isNewline).joined(separator: " ")
            return (nil, "curl ended \(output.status)" + (said.isEmpty ? "" : ": \(said)"), Self.transient(status: status, said: said))
        }

        static func transient(status: Swift.Int32, said: Swift.String) -> Swift.Bool {
            switch status {
            case 5, 6, 7, 28, 35, 52, 55, 56:
                return true

            case 22:
                guard let range = said.firstRange(of: "returned error: ") else { return false }
                let code = Swift.Int(said[range.upperBound...].prefix { $0.isNumber }) ?? 0
                return code >= 500 || code == 408 || code == 429

            default:
                return false
            }
        }

        static func retrying(
            _ subject: Swift.String,
            from location: Swift.String,
            option: Swift.String,
            waits: [Swift.UInt8] = Self.waits,
            clock: some Swift.Clock<Swift.Duration> = Swift.ContinuousClock(),
            _ attempt: () async throws(Fleet.Error) -> (text: Swift.String?, said: Swift.String, again: Swift.Bool)
        ) async throws(Fleet.Error) -> Swift.String {
            var left = Swift.ArraySlice(waits)
            var tried = 0
            while true {
                tried += 1
                let answer = try await attempt()
                if let text = answer.text { return text }
                guard answer.again, let wait = left.popFirst() else {
                    throw .unmeasured(
                        "cannot read \(subject) from \(location) (\(tried) of \(waits.count + 1) attempts): \(answer.said); give a copy with \(option) <path>"
                    )
                }
                do { try await clock.sleep(for: .seconds(wait)) } catch {}
            }
        }
    }
#endif
