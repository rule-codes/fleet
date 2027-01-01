#if Command
    import Fleet
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Fork.Issues.Release {
        @Suite struct Test {
            typealias Release = Fleet.Application.Fork.Issues.Release

            @Test func `a version is two or more numbers with dots between, with or without a v`() {
                #expect(Release.version("v1.2.3") == "1.2.3")
                #expect(Release.version("10.4") == "10.4")
                for tag in ["1", "v1", "1..2", "1.2-beta", "1.2.", "", "v", "swift-6.4", "1.٢"] { #expect(Release.version(tag) == nil, "\(tag)") }
            }

            @Test func `a tag that is no version is newer than nothing, and nothing is newer than it`() {
                #expect(Release.newer("1.10.0", than: "1.9.0"))
                #expect(!Release.newer("1.9.0", than: "1.9.0"))
                #expect(!Release.newer("latest", than: "1.9.0"))
                #expect(!Release.newer("1.9.0", than: "main"))
            }

            @Test func `the tags after a version, up to the latest, are listed once and in order`() {
                let listed = ["1.10.0", "1.9.0", "1.2.0", "2.0.0", "1.10.0", "nightly"].map { "a1\trefs/tags/\($0)" }.joined(separator: "\n") + "\nno tag\n"
                #expect(Release.tags(listed, after: "1.2.0", to: "1.10.0") == ["1.9.0", "1.10.0"])
                #expect(Release.tags("", after: "1.2.0", to: "1.3.0") == ["1.3.0"])
            }

            @Test func `a native file is told by its extension, in any case of letters`() {
                let changed = ["Sources/C/a.c", "Sources/C/B.HPP", "Sources/A/a.swift", "x.c/README", "Makefile", "a.S"]
                #expect(Release.native(in: changed.joined(separator: "\n")) == ["Sources/C/a.c", "Sources/C/B.HPP", "a.S"])
            }
        }
    }
#endif
