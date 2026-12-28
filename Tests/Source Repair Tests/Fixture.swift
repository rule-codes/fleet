#if Command
    import Git
    import Fleet
    import Source_Measurement
    import Source_Profile
    import Synchronization

    @testable import Source_Repair

    enum Fixture {
        static let subject = Fleet.Source.Subject(
            identity: "rule-codes/example",
            root: "/repo",
            artifacts: [artifact("A.swift"), artifact("B.swift")]
        )
        static let files = ["A.swift": bytes("a"), "B.swift": bytes("b")]
        static let profile = Fleet.Source.Profile.Digest("profile")
        static let sources = Fleet.Source.Files.digest([
            .init(path: "A.swift", contents: bytes("a")), .init(path: "B.swift", contents: bytes("b")),
        ])
        static let engine = Fleet.Source.Engine.ID("swift-format")
        static let rule = Fleet.Source.Check.ID(engine: engine, token: "format")

        static func artifact(_ path: Git.Path) -> Fleet.Source.Artifact {
            .init(path: path, kind: .swift, purpose: .governedSource, provenance: .authored, digest: .init("00"))
        }

        static func bytes(_ text: Swift.String) -> [Swift.UInt8] { Swift.Array(text.utf8) }

        static func digest(_ text: Swift.String) -> Swift.String { Fleet.Source.Files.digest(of: bytes(text)) }

        static func reason(_ result: Swift.Result<Swift.Void, Fleet.Source.Reason>) -> Fleet.Source.Reason? {
            guard case .failure(let reason) = result else { return nil }
            return reason
        }

        final class Memory: Swift.Sendable {
            let files: Mutex<[Swift.String: [Swift.UInt8]]>
            let log = Mutex<[Swift.String]>([])
            let refused: Swift.Set<Swift.String>

            init(_ files: [Swift.String: [Swift.UInt8]] = Fixture.files, refusing refused: Swift.Set<Swift.String> = []) {
                self.files = Mutex(files)
                self.refused = refused
            }

            var texts: [Swift.String: Swift.String] {
                files.withLock { $0.mapValues { Swift.String(decoding: $0, as: Swift.UTF8.self) } }
            }

            private func act(_ act: Swift.String) -> Fleet.Source.Reason? {
                log.withLock { $0.append(act) }
                return refused.contains(act) ? .init(code: "refused", detail: act) : nil
            }

            var disk: Fleet.Source.Repair.Disk {
                .init(
                    exists: { path in self.files.withLock { $0[path] != nil } },
                    read: { path in
                        if let reason = self.act("read \(path)") { return .failure(reason) }
                        guard let contents = self.files.withLock({ $0[path] }) else {
                            return .failure(.init(code: "missing", detail: path))
                        }
                        return .success(contents)
                    },
                    write: { path, contents in
                        let text = Swift.String(decoding: contents, as: Swift.UTF8.self)
                        if let reason = self.act("write \(path) \(text)") { return .failure(reason) }
                        self.files.withLock { $0[path] = contents }
                        return .success(())
                    },
                    move: { from, to in
                        if let reason = self.act("move \(from) \(to)") { return .failure(reason) }
                        self.files.withLock { $0[to] = $0.removeValue(forKey: from) }
                        return .success(())
                    },
                    delete: { path in
                        if let reason = self.act("delete \(path)") { return .failure(reason) }
                        self.files.withLock { $0[path] = nil }
                        return .success(())
                    }
                )
            }
        }
    }
#endif
