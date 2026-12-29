#if Command
    import File_System
    import Kernel
    import Process
    import Fleet
    import Fleet_Policy

    extension Fleet.Application.Version {
        enum Release {}
    }

    extension Fleet.Application.Version.Release {
        static var location: Swift.String { "\(repository)/releases/download/build" }

        static var repository: Swift.String { Fleet.Policy.current.binary.address }

        static var asset: Swift.String? {
            #if os(Linux) && arch(x86_64)
                "\(Fleet.Policy.current.binary.product.underlying)-linux-x86_64"
            #elseif os(macOS) && arch(arm64)
                "\(Fleet.Policy.current.binary.product.underlying)-macos-arm64"
            #else
                nil
            #endif
        }

        static var compression: (suffix: Swift.String, tool: Swift.String) {
            #if os(macOS)
                ("gz", "gzip")
            #else
                ("xz", "xz")
            #endif
        }

        static func commits(of asset: Swift.String) -> [Swift.String]? {
            guard let text = Self.output("curl", ["-fsSL", "--max-time", "30", "\(location)/\(asset).commits"]) else {
                return nil
            }
            let commits = text.split(separator: "\n").map(Swift.String.init).filter(Self.commit)
            return commits.isEmpty ? nil : commits
        }

        static func head() -> Swift.String? {
            guard let text = Self.output("git", ["ls-remote", repository, "refs/heads/main"]) else { return nil }
            let head = Swift.String(text.prefix(40))
            return Self.commit(head) ? head : nil
        }

        static func install(_ asset: Swift.String, at path: Swift.String) throws(Fleet.Error) {
            let staging = "\(path)-\(Kernel.Process.ID.current)"
            let compressed = "\(staging).\(compression.suffix)"
            guard let file = Fleet.Application.Version.path(staging), let target = Fleet.Application.Version.path(path) else {
                throw .filesystem("\(staging) or \(path) is not a path")
            }
            defer { for leftover in [staging, compressed] { Fleet.Application.Sweep.remove(leftover) } }
            let url = "\(location)/\(asset).\(compression.suffix)"
            guard Self.output("curl", ["-fsSL", "--max-time", "600", "-o", compressed, url]) != nil else {
                throw .process("cannot download \(url)")
            }
            guard Self.output(compression.tool, ["-d", "-f", compressed]) != nil else {
                throw .process("cannot expand \(compressed) with \(compression.tool)")
            }
            do throws(File.System.Metadata.Permissions.Error) {
                try File.System.Metadata.Permissions.set(.executable, at: file)
            } catch {
                throw .filesystem("cannot make \(staging) executable: \(error)")
            }
            do throws(File.System.Move.Error) {
                try File.System.Move.move(
                    from: file,
                    to: target,
                    options: .init(overwrite: true)
                )
            } catch {
                throw .filesystem("cannot replace \(path): \(error)")
            }
        }

        static func commit(_ text: Swift.String) -> Swift.Bool {
            text.utf8.count == 40 && text.utf8.allSatisfy { (0x30...0x39).contains($0) || (0x61...0x66).contains($0) }
        }

        static func output(_ executable: Swift.String, _ arguments: [Swift.String]) -> Swift.String? {
            let output: Process.Output
            do throws(Process.Error) {
                output = try Process.Spawn.run(.init(executable: executable, arguments: arguments, stdout: .pipe, stderr: .pipe))
            } catch {
                return nil
            }
            guard case .exited(0) = output.status else { return nil }
            return output.stdout.map { Swift.String(decoding: $0, as: Swift.UTF8.self) }
        }
    }
#endif
