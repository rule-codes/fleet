#if Command
    import Fleet_Command_Test_Support
    import Process
    import Process_Current
    import Fleet
    import Synchronization
    import Standard_Library_Extensions_Test_Support
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Command

    extension Fleet.Application.Sweep.Database {
        @Suite struct Test {
            @Test
            func `the server trusts every connection without a password, and takes one when it is set`() {
                let open = Fleet.Application.Sweep.Database.docker(image: "postgres:18", tls: "", hasPassword: false)
                #expect(open.last == "postgres:18")
                #expect(open.contains("POSTGRES_HOST_AUTH_METHOD=trust"))
                #expect(!open.contains("POSTGRES_PASSWORD"))
                let closed = Fleet.Application.Sweep.Database.docker(image: "postgres:18", tls: "", hasPassword: true)
                #expect(closed.contains("POSTGRES_PASSWORD"))
                #expect(closed.contains("POSTGRES_INITDB_ARGS=--auth-host=scram-sha-256"))
                #expect(!closed.contains("POSTGRES_HOST_AUTH_METHOD=trust"))
            }

            @Test
            func `with TLS the server reads the key and the certificate made in the folder`() {
                let command = Fleet.Application.Sweep.Database.docker(image: "postgres:18", tls: "/t", hasPassword: false)
                #expect(command.contains("/t:/tls:ro"))
                #expect(command.suffix(7) == ["postgres:18", "-c", "ssl=on", "-c", "ssl_cert_file=/tls/server.crt", "-c", "ssl_key_file=/tls/server.key"])
                #expect(Fleet.Application.Sweep.Database.certificate(in: "/t").allSatisfy { $0.contains("/t/server.key") })
            }

            #if !os(Windows)
                static let variables = ["POSTGRES_USER": "u", "POSTGRES_DB": "d", "POSTGRES_PASSWORD": "", "GITHUB_ENV": ""]

                @Test(.hang)
                func `a server that takes TLS gets a key and a certificate, and the next steps get their file`() async throws {
                    let stage = try Fleet.Application.Stage()
                    for tool in ["docker", "openssl", "sudo"] { try stage.tool(tool, "exit 0") }
                    let shown = try await stage.run("sweep", "database", "--image", "postgres:18", "--tls", "tls", environment: Self.variables)
                    let exported = "POSTGRES_TLS_CA=\(stage.root)/tls/server.crt\n"
                    #expect(shown.out == exported + "The database answers\n")
                    #expect(
                        try stage.calls == [
                            "openssl req -x509 -newkey rsa:2048 -nodes -days 1 -subj /CN=localhost -addext subjectAltName=DNS:localhost,IP:127.0.0.1 -keyout \(stage.root)/tls/server.key -out \(stage.root)/tls/server.crt",
                            "sudo chown 999:999 \(stage.root)/tls/server.key \(stage.root)/tls/server.crt", "sudo chmod 600 \(stage.root)/tls/server.key",
                            "docker run -d --name database --network host -e POSTGRES_USER -e POSTGRES_DB -e POSTGRES_HOST_AUTH_METHOD=trust -v \(stage.root)/tls:/tls:ro postgres:18 -c ssl=on -c ssl_cert_file=/tls/server.crt -c ssl_key_file=/tls/server.key",
                            "docker exec database pg_isready -h localhost -U u -d d",
                        ]
                    )
                    let set = Self.variables.merging(["GITHUB_ENV": "\(stage.root)/env", "POSTGRES_PASSWORD": "p"]) { $1 }
                    for expected in [exported, exported + exported] {
                        #expect(try await stage.run("sweep", "database", "--image", "i", "--tls", "tls", environment: set).out == "The database answers\n")
                        #expect(try stage.text("env") == expected)
                    }
                    #expect(try stage.calls.contains { $0.contains("-e POSTGRES_PASSWORD -e POSTGRES_INITDB_ARGS=--auth-host=scram-sha-256 -v ") })
                }

                @Test(.hang, arguments: [false, true])
                func `a server is asked once a second for a minute, and its log is shown when it never answers`(isCancelled: Swift.Bool) async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("docker", "case \"$*\" in *pg_isready*) exit 1;; logs*) echo 'no space';; esac")
                    let result = await #expect(processExitsWith: .exitCode(1), observing: [\.standardOutputContent, \.standardErrorContent]) {
                        [root = stage.root as Swift.String, variables = Self.variables as [Swift.String: Swift.String], isCancelled = isCancelled as Swift.Bool] in
                        try await Fleet.Instance.$current.withValue(.tested) {
                            try Fleet.Application.Stage.enter(root, variables)
                            let clock = Fleet.Application.Stage.Still(isCancelled: isCancelled)
                            let code = try await Fleet.Application.Sweep.Database(image: "i").start(clock: clock)
                            #expect(clock.slept.withLock { $0 } == Swift.Array(repeating: .seconds(1), count: isCancelled ? 0 : 60))
                            Process.Exit.normal(code)
                        }
                    }
                    let ended = try #require(result)
                    #expect(Swift.String(decoding: ended.standardOutputContent, as: Swift.UTF8.self) == "no space\n")
                    #expect(Swift.String(decoding: ended.standardErrorContent, as: Swift.UTF8.self) == "rule codes sweep database: the server did not answer within a minute\n")
                    #expect(try stage.calls.count == 62)
                }

                @Test(.hang)
                func `a server that cannot be started, or is not described, ends with the status 2`() async throws {
                    let stage = try Fleet.Application.Stage()
                    try stage.tool("docker", "exit 7")
                    #expect(try await stage.run("sweep", "database", "--image", "i", exit: 2, environment: Self.variables).err == "rule codes sweep database: docker run -d ended with 7\n")
                    #expect(
                        try await stage.run("sweep", "database", exit: 2, environment: Self.variables).err
                            == "rule codes sweep database: --image, POSTGRES_USER and POSTGRES_DB are needed\n"
                    )
                }
            #endif
        }
    }
#endif
