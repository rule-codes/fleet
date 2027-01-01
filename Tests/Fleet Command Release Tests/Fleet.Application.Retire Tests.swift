#if Command
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Retire {
        @Suite struct Test {}
    }

    extension Fleet.Application.Retire.Test {
        @Test
        func `retire with no build output refuses and deletes nothing`() {
            let command = Fleet.Application.Retire(directories: ["."])
            #expect(throws: (any Swift.Error).self) { try command.outcome() }
        }

        #if !os(Windows)
            @Test(.hang)
            func `each forwarder no log uses is deleted, with a file it leaves empty, and what rename wrote again keeps none`() async throws {
                let stage = try Fleet.Application.Stage()
                func forwarder(_ old: Swift.String, _ new: Swift.String) -> Swift.String { "@available(*, deprecated, renamed: \"\(new)\")\npublic typealias \(old) = \(new)\n" }
                try stage.write("import Kit\n\n" + forwarder("Gone", "Kept"), to: "kit/Gone.swift")
                try stage.write("public struct Kept {}\n" + forwarder("Used", "Kept") + forwarder("Old", "Kept"), to: "kit/Kept.swift")
                try stage.write(forwarder("Used", "Kept"), to: "kit/Only.swift")
                try stage.write("public struct Plain {}\n", to: "kit/Plain.swift")
                _ = try await stage.repository("kit")
                func warning(_ place: Swift.String, _ old: Swift.String) -> Swift.String { "\(place): warning: '\(old)' is deprecated: renamed to 'Kept' [#DeprecatedDeclaration]\n" }
                try stage.write(warning("/user/a.swift:1:2", "Used") + warning("\(stage.root)/kit/Plain.swift:3:4", "Old"), to: "log")
                try stage.write("noise\nrenamed \(stage.root)/kit/Plain.swift:3:4: Old to Kept\n", to: "renamed")
                let ended = try await stage.run("retire", "--log", "log", "--renamed", "renamed", "kit")
                let kit = "\(stage.root)/kit"
                #expect(
                    ended.out == """
                        deleted \(kit)/Gone.swift:3: Gone
                        deleted \(kit)/Kept.swift:4: Old
                        kept \(kit)/Kept.swift:2: Used, still used
                        kept \(kit)/Only.swift:1: Used, still used
                        rule codes retire: 2 forwarders deleted, 2 kept, 1 files written, 1 files deleted

                        """
                )
                #expect(try !stage.exists("kit/Gone.swift"))
                #expect(try stage.text("kit/Kept.swift") == "public struct Kept {}\n" + forwarder("Used", "Kept"))
                let again = try await stage.run("retire", "--log", "log", "--renamed", "renamed", "kit", exit: 2)
                #expect(again.err.hasPrefix("rule codes retire: cannot read \(kit)/Gone.swift: "))
            }

            @Test
            func `a file that is not there cannot be deleted`() throws {
                let stage = try Fleet.Application.Stage()
                let file = try Fleet.Application.Rename.path("\(stage.root)/none")
                let error = #expect(throws: Fleet.Error.self) { try Fleet.Application.Retire.delete(file) }
                #expect(error.map { "\($0)" }?.hasPrefix("cannot delete \(file): ") == true)
            }
        #endif
    }
#endif
