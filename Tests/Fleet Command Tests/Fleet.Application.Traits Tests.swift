#if Command
    import Fleet_Command_Test_Support
    import Fleet
    import Fleet_Manifest
    import Tagged
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Traits {
        @Suite(.instance) struct Test {
            static let manifest = """
                let package = Package(
                    name: "film",
                    dependencies: [
                        .package(url: "https://github.com/rule-codes/picture", branch: "main", traits: ["PNG", "Coder"]),
                        .package(url: "https://github.com/rule-codes/sound", branch: "main"),
                        .package(url: "https://github.com/rule-codes/path", branch: "main"),
                    ],
                    targets: []
                )
                """

            static let census = """
                {"traits":[\
                {"package":"rule-codes/film","dependency":"picture","from":"rule-codes/picture","named":["PNG","Coder"],\
                "required":[{"product":"Picture PNG","target":"Picture PNG","traits":["PNG"],"named":true},\
                {"product":"Picture Metal","target":"Picture Metal","traits":["Metal"],"named":false}],\
                "unneeded":["Coder"]},\
                {"package":"rule-codes/film","dependency":"sound","from":"rule-codes/sound","named":["default"],\
                "required":[{"product":"Sound File","target":"Sound File","traits":["File"],"named":false}],"unneeded":[]},\
                {"package":"rule-codes/film","dependency":"path","from":"rule-codes/path","named":["default"],\
                "required":[],"unneeded":[]},\
                {"package":"rule-codes/film/Examples","dependency":"picture","from":"rule-codes/picture","named":[],\
                "required":[],"unneeded":["PNG"]}]}
                """
        }
    }

    extension Fleet.Application.Traits.Test {
        @Test
        func `the missing trait is added and the unneeded one removed`() throws {
            let (text, lines) = try Fleet.Application.Traits.repaired(Self.manifest, census: Self.census, package: "rule-codes/film")
            #expect(text.contains(#".package(url: "https://github.com/rule-codes/picture", branch: "main", traits: ["PNG", "Metal"]),"#))
            #expect(lines == ["rule codes traits: rule-codes/film: picture: added Metal, removed Coder", "rule codes traits: rule-codes/film: sound: added File"])
        }

        @Test
        func `a declaration without traits keeps its default traits`() throws {
            let (text, _) = try Fleet.Application.Traits.repaired(Self.manifest, census: Self.census, package: "rule-codes/film")
            #expect(text.contains(#".package(url: "https://github.com/rule-codes/sound", branch: "main", traits: ["default", "File"]),"#))
            #expect(text.contains(#".package(url: "https://github.com/rule-codes/path", branch: "main"),"#))
        }

        @Test
        func `a second run changes nothing`() throws {
            let (once, _) = try Fleet.Application.Traits.repaired(Self.manifest, census: Self.census, package: "rule-codes/film")
            let (twice, lines) = try Fleet.Application.Traits.repaired(once, census: Self.census, package: "rule-codes/film")
            #expect(twice == once)
            #expect(lines == ["rule codes traits: rule-codes/film: every declaration names its derived traits"])
        }

        @Test
        func `a nested manifest reads only its own rows`() throws {
            let derivation = try Fleet.Application.Traits.derivation(Self.census, package: "rule-codes/film/Examples")
            #expect(derivation.dependencies.map(\.identity) == ["picture"])
            #expect(derivation.dependencies.first?.unneeded == ["PNG"])
        }

        @Test
        func `an answer that is not JSON is refused`() {
            #expect(throws: Fleet.Error.self) {
                _ = try Fleet.Application.Traits.derivation("not json", package: "rule-codes/film")
            }
        }

        @Test
        func `an answer without a traits array is refused, and a row without a dependency or a product is left out`() throws {
            #expect {
                try Fleet.Application.Traits.derivation("{}", package: "rule-codes/film")
            } throws: {
                "\($0)".contains("census's traits hold no traits array")
            }
            let answer = """
                {"traits": [{"package": "rule-codes/film"}, {"package": "Rule-Codes/Film", "dependency": "sound"},
                {"package": "rule-codes/film", "dependency": "picture", "required": [{"traits": ["A"]}, {"product": "P", "traits": ["B", 1], "named": true}, {"product": "Q", "target": "R"}], "unneeded": ["C", 2]}]}
                """
            let dependencies = try Fleet.Application.Traits.derivation(answer, package: "rule-codes/film").dependencies
            #expect(dependencies.map(\.identity) == ["sound", "picture"])
            let picture = try #require(dependencies.last)
            #expect(picture.unneeded == ["C"])
            #expect(picture.required == [.init(product: "P", target: "P", traits: ["B"], isNamed: true), .init(product: "Q", target: "R", traits: [], isNamed: false)])
            #expect(dependencies.first?.required.isEmpty == true)
        }

        #if !os(Windows)
            private static func stage(origin: Swift.String = "https://github.com/rule-codes/film.git") async throws -> Fleet.Application.Stage {
                let stage = try Fleet.Application.Stage()
                try stage.write(manifest, to: "film/Package.swift")
                try stage.write(manifest, to: "film/Examples/Package.swift")
                try stage.write(census, to: "census.json")
                _ = try await stage.repository("film", origin: origin)
                return stage
            }

            @Test(.hang)
            func `the manifest here is written once, and one in a folder of the checkout by its own rows`() async throws {
                let stage = try await Self.stage()
                let first = try await stage.run("traits", "--census", "../census.json", in: "film")
                #expect(first.out == "rule codes traits: rule-codes/film: picture: added Metal, removed Coder\nrule codes traits: rule-codes/film: sound: added File\n")
                let written = try stage.text("film/Package.swift")
                #expect(written.contains(#"branch: "main", traits: ["PNG", "Metal"]),"#))
                #expect(try await stage.run("traits", "--census", "../census.json", in: "film").out == "rule codes traits: rule-codes/film: every declaration names its derived traits\n")
                #expect(try stage.text("film/Package.swift") == written)
                let nested = try await stage.run("traits", "--census", "../../census.json", in: "film/Examples")
                #expect(nested.out == "rule codes traits: rule-codes/film/Examples: picture: removed PNG\n")
                #expect(try stage.text("film/Examples/Package.swift").contains(#"traits: ["Coder"]),"#))
            }

            @Test(.hang)
            func `the derivation is asked of census by the repository's name`() async throws {
                let stage = try await Self.stage()
                try stage.tool("curl", "cat '\(stage.root)/census.json'")
                #expect(try await stage.run("traits", in: "film").out.contains("sound: added File"))
                #expect(try stage.calls.last?.hasSuffix(" https://rule.codes/repositories/traits.json?repository=rule-codes/film") == true)
            }

            @Test(.hang)
            func `a folder that is no package, and a package that is no checkout, are refused`() async throws {
                let stage = try Fleet.Application.Stage()
                #expect(try await stage.run("traits", exit: 1, in: "none").err.contains("run it in a package directory; \(stage.root)/none has no Package.swift"))
                try stage.write(Self.manifest, to: "bare/Package.swift")
                #expect(try await stage.run("traits", exit: 1, in: "bare").err.contains("cannot read the Git checkout at \(stage.root)/bare: "))
            }
        #endif
    }
#endif
