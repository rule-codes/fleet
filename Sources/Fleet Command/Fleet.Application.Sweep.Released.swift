#if Command
    import Fleet
    import Fleet_Shader

    extension Fleet.Application.Sweep {
        struct Released: Sendable {
            let swift: Swift.String
            let sdks: Swift.String
        }
    }

    extension Fleet.Application.Sweep.Released {
        static var kit: Swift.String { "with Swift \(Fleet::Fleet.Shader.release) and \(Fleet::Fleet.Shader.sdk)" }

        static func settings(platform: Swift.String, flags: [Swift.String]) -> [Swift.String] {
            [platform] + (platform == "embedded" ? ["released:\(Fleet::Fleet.Shader.release)"] : []) + flags
        }

        static func runs(_ compiler: Swift.String) -> Swift.Bool {
            compiler.contains("swift-\(Fleet::Fleet.Shader.release)-RELEASE")
        }

        func build(_ target: Swift.String) -> [Swift.String] {
            [
                "build", "-c", "release", "--swift-sdk", Fleet::Fleet.Shader.sdk, "--swift-sdks-path", sdks,
                "-Xswiftc", "-Osize", "--target", target,
            ]
        }
    }
#endif
