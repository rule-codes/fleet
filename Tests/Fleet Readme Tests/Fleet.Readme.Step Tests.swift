#if Command
    import Fleet
    import Fleet_Readme
    import Testing

    @Suite struct `Fleet.Readme.Step Tests` {
        typealias Step = Fleet.Readme.Step

        static let package = #".package(url: "https://github.com/o/p", exact: "1.0.0")"#

        static func step(_ platforms: Swift.String..., package: Swift.String = Self.package) throws -> Step {
            try .init(readme: "## Install\n- `\(package)`\n## Platforms\n" + platforms.map { "- \($0)" }.joined(separator: "\n"))
        }

        static func platforms(_ steps: Step...) -> Swift.Substring? {
            Step.project(taking: steps).split(separator: "\n").first { $0.contains("platforms") }
        }

        @Test func `the lines of a README are read outside fences, and those that name no code are passed over`() throws {
            let step = try Step(
                readme: """
                    # p

                    ## Install

                    ```
                    - `.package(url: "https://github.com/o/fenced", branch: "main")`
                    ```

                    - Take it.
                    - `\(Self.package)`
                    - `.product(name: "P", package: "p")`, which needs `traits: ["A", "B"]` on the `.package` line
                    - `.product(name: "Q", package: "p")`, which needs `traits: ["B"]` on the `.package` line
                    - `swift build`

                    ## Platforms

                    - macOS 26

                    ## Traits

                    - `A`
                    """
            )
            #expect(step.package == Self.package.dropLast() + #", traits: ["A", "B"])"#)
            #expect(step.products == [#".product(name: "P", package: "p")"#, #".product(name: "Q", package: "p")"#])
            #expect(step.platforms == ["macOS 26"])
        }

        @Test func `a package line without traits is taken as it stands, and one that is cut off is refused`() throws {
            #expect(try Step(readme: "## Install\n- `\(Self.package)`").package == Self.package)
            #expect(throws: Fleet.Error.configuration("the README has no line a user can copy to take the package")) {
                try Step(readme: "## Install\n- `.package(url: x`")
            }
        }

        @Test func `a project asks the newest version of each platform that its packages name`() throws {
            #expect(
                try Self.platforms(Self.step("macOS 9.10", "iOS 26"), Self.step("macOS 9.9", "iOS 26.1"), Self.step("linux", "tvOS 9 beta"))
                    == #"    platforms: [.macOS("9.10"), .iOS("26.1")],"#
            )
            #expect(try Self.platforms(Self.step("linux")) == nil)
        }

        @Test(arguments: [("branch: \"main\"", false), ("revision: \"ab\"", false), ("exact: \"1.0.0\"", true), ("from: \"1.0.0\"", true)])
        func `only a line that names a version takes one`(requirement: Swift.String, takes: Swift.Bool) throws {
            #expect(try Self.step(package: ".package(url: \"u\", \(requirement))").takesVersion == takes)
            #expect(try !Self.step(package: ".package(path: \"../p\")").takesVersion)
        }

        @Test func `a bullet of the laws goes on in the indented lines below it`() {
            #expect(Fleet.Readme.bullets(in: "## Laws \n  lost\n- `a`\n  b\n   c\n \n- d\ne\n## Other\n- f") == ["`a` b c", "d"])
        }
    }
#endif
