#if Command
    import Fleet_Command_Test_Support
    import Fleet
    import Standard_Library_Extensions_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Devices {
        @Suite struct Test {
            static func refusal(_ repositories: Swift.String, _ platforms: Swift.String) -> Swift.String {
                do throws(Fleet.Error) {
                    return try Fleet.Application.Sweep.Devices.line(repositories: repositories, platforms: platforms)
                } catch {
                    return "\(error)"
                }
            }

            @Test
            func `the platforms are written joined by commas`() throws {
                #expect(try Fleet.Application.Sweep.Devices.line(repositories: "a b", platforms: "ios  tvos") == "platforms=ios,tvos\n")
            }

            @Test
            func `an unknown platform or no repository is refused`() {
                #expect(Self.refusal("a", "ios macos") == "ios macos is not some of ios, tvos, watchos and visionos, each once")
                #expect(Self.refusal("a", "ios ios") == "ios ios is not some of ios, tvos, watchos and visionos, each once")
                #expect(Self.refusal("  ", "ios") == "name at least one repository")
            }

            #if !os(Windows)
                @Test(.hang)
                func `the platforms go behind what the output holds, and are shown where there is none`() async throws {
                    let stage = try Fleet.Application.Stage()
                    #expect(try await stage.run("sweep", "devices", "--repositories", "a").out == "platforms=ios,tvos,watchos,visionos\n")
                    for expected in ["platforms=ios\n", "platforms=ios\nplatforms=ios\n"] {
                        #expect(try await stage.run("sweep", "devices", "--repositories", "a", "--platforms", "ios", "--output", "out").out.isEmpty)
                        #expect(try stage.text("out") == expected)
                    }
                    #expect(try await stage.run("sweep", "devices", exit: 1).err == "::error::name at least one repository\n")
                    #expect(try await stage.run("sweep", "devices", "--repositories", "a", "--output", ".", exit: 2).err.hasPrefix("rule codes sweep devices: "))
                }
            #endif
        }
    }
#endif
