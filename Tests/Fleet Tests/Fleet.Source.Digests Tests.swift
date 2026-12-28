#if Command
    import File_System
    import Git
    import Fleet
    import Fleet_Source
    import Source_Profile
    import Testing

    private func digest(_ hex: Character) -> Fleet.Source.Profile.Digest { .init(Swift.String(repeating: hex, count: 64)) }

    @Test
    func `a file that has not changed is not hashed again`() throws {
        let root = Fixture.temporaryPath(Fixture.uniqueName())
        try Fixture.createDirectory(root)
        defer { try? Fixture.remove(root) }
        let path = Fixture.join(root, "tool")
        let file = try File.Path(path)
        try Fixture.write(bytes: Swift.Array("one".utf8), to: path)

        let digests = Fleet.Source.Digests()
        var hashed = 0
        let first = digests.digest(of: file) { () -> Fleet.Source.Profile.Digest in
            hashed += 1
            return digest("a")
        }
        let second = digests.digest(of: file) { () -> Fleet.Source.Profile.Digest in
            hashed += 1
            return digest("b")
        }
        #expect(first == digest("a"))
        #expect(second == digest("a"))
        #expect(hashed == 1)
    }

    @Test
    func `a file that changed is hashed again`() throws {
        let root = Fixture.temporaryPath(Fixture.uniqueName())
        try Fixture.createDirectory(root)
        defer { try? Fixture.remove(root) }
        let path = Fixture.join(root, "tool")
        let file = try File.Path(path)
        try Fixture.write(bytes: Swift.Array("one".utf8), to: path)

        let digests = Fleet.Source.Digests()
        _ = digests.digest(of: file) { () -> Fleet.Source.Profile.Digest in digest("a") }
        try Fixture.write(bytes: Swift.Array("two".utf8), to: path)
        let again = digests.digest(of: file) { () -> Fleet.Source.Profile.Digest in digest("b") }
        #expect(again == digest("b"))
    }

    @Test
    func `the digests a run keeps in a tools directory serve the next run`() throws {
        let root = Fixture.temporaryPath(Fixture.uniqueName())
        try Fixture.createDirectory(root)
        defer { try? Fixture.remove(root) }
        let path = Fixture.join(root, "tool")
        let file = try File.Path(path)
        try Fixture.write(bytes: Swift.Array("one".utf8), to: path)
        let tools = File.Directory(try File.Path(root))

        let earlier = Fleet.Source.Digests()
        earlier.keep(in: tools)
        _ = earlier.digest(of: file) { () -> Fleet.Source.Profile.Digest in digest("a") }

        let later = Fleet.Source.Digests()
        later.keep(in: tools)
        var hashed = false
        let kept = later.digest(of: file) { () -> Fleet.Source.Profile.Digest in
            hashed = true
            return digest("b")
        }
        #expect(kept == digest("a"))
        #expect(!hashed)
    }

    @Test
    func `a file that cannot be inspected is always hashed`() {
        let digests = Fleet.Source.Digests()
        var hashed = 0
        for _ in 0..<2 {
            _ = digests.digest(of: "/nonexistent/rule-digests-test") { () -> Fleet.Source.Profile.Digest in
                hashed += 1
                return digest("a")
            }
        }
        #expect(hashed == 2)
    }

    @Test
    func `a file that changes while it is hashed is hashed again`() throws {
        let root = Fixture.temporaryPath(Fixture.uniqueName())
        try Fixture.createDirectory(root)
        defer { try? Fixture.remove(root) }
        let path = Fixture.join(root, "tool")
        let file = try File.Path(path)
        try Fixture.write(bytes: Swift.Array("one".utf8), to: path)

        let digests = Fleet.Source.Digests()
        let first = try digests.digest(of: file) { () throws -> Fleet.Source.Profile.Digest in
            try Fixture.write(bytes: Swift.Array("longer".utf8), to: path)
            return digest("a")
        }
        #expect(first == digest("a"))
        #expect(digests.digest(of: file) { () -> Fleet.Source.Profile.Digest in digest("b") } == digest("b"))
    }

    @Test
    func `the record holds one line for each file that is still the same, and a line of another form is passed over`() throws {
        let root = Fixture.temporaryPath(Fixture.uniqueName())
        try Fixture.createDirectory(root)
        defer { try? Fixture.remove(root) }
        let paths = ["one", "two", "three"].map { Fixture.join(root, $0) }
        for path in paths { try Fixture.write(bytes: Swift.Array("one".utf8), to: path) }
        let tools = File.Directory(try File.Path(root))
        let record = Fixture.join(root, Fleet.Source.Digests.record)
        func lines() throws -> [Swift.Substring] {
            Swift.String(decoding: try Fixture.readBytes(record), as: Swift.UTF8.self).split(separator: "\n")
        }

        let digests = Fleet.Source.Digests()
        digests.keep(in: tools)
        digests.keep(in: tools)
        for path in paths { _ = digests.digest(of: try File.Path(path)) { () -> Fleet.Source.Profile.Digest in digest("a") } }
        let kept = try lines()
        #expect(kept.count == 3)
        #expect(kept.allSatisfy { $0.split(separator: "\t").count == 3 && $0.hasSuffix(digest("a").hex) })

        try Fixture.write(bytes: Swift.Array("changed".utf8), to: paths[0])
        _ = digests.digest(of: try File.Path(paths[2])) { () -> Fleet.Source.Profile.Digest in digest("b") }
        try Fixture.write(bytes: Swift.Array("changed".utf8), to: paths[2])
        _ = digests.digest(of: try File.Path(paths[2])) { () -> Fleet.Source.Profile.Digest in digest("b") }
        let after = try lines()
        #expect(after.count == 2)
        let good = try #require(after.first { $0.hasPrefix(paths[1] + "\t") })
        #expect(after.contains { $0.hasPrefix(paths[2] + "\t") && $0.hasSuffix(digest("b").hex) })

        let fields = good.split(separator: "\t")
        let bad = [
            "\t\(fields[1])\t\(fields[2])", "\(fields[0])\t\(fields[1])", "\(fields[0])\t\(fields[1])\tshort", "\(good)\tmore", "", "words",
        ]
        try Fixture.write(bytes: Swift.Array(bad.joined(separator: "\n").utf8), to: record)
        let reader = Fleet.Source.Digests()
        reader.keep(in: tools)
        #expect(reader.digest(of: try File.Path(paths[1])) { () -> Fleet.Source.Profile.Digest in digest("c") } == digest("c"))
    }

    @Test
    func `a digest of this run stands above the record, and a record that cannot be written is no error`() throws {
        let root = Fixture.temporaryPath(Fixture.uniqueName())
        try Fixture.createDirectory(root)
        defer { try? Fixture.remove(root) }
        let path = Fixture.join(root, "tool")
        let file = try File.Path(path)
        try Fixture.write(bytes: Swift.Array("one".utf8), to: path)
        let tools = File.Directory(try File.Path(root))
        let earlier = Fleet.Source.Digests()
        earlier.keep(in: tools)
        _ = earlier.digest(of: file) { () -> Fleet.Source.Profile.Digest in digest("a") }

        let later = Fleet.Source.Digests()
        _ = later.digest(of: file) { () -> Fleet.Source.Profile.Digest in digest("b") }
        later.keep(in: tools)
        #expect(later.digest(of: file) { () -> Fleet.Source.Profile.Digest in digest("c") } == digest("b"))

        let lost = Fleet.Source.Digests()
        lost.keep(in: File.Directory(try File.Path(Fixture.join(root, "missing"))))
        #expect(lost.digest(of: file) { () -> Fleet.Source.Profile.Digest in digest("d") } == digest("d"))
    }
#endif
