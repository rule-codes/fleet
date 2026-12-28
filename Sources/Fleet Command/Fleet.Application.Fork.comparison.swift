#if Command
    import Version
    import File_System
    import JSON
    import Process
    import Fleet
    import Fleet_Fork

    extension Fleet.Application.Fork {
        static func comparison(of repository: Swift.String, matching version: Swift.String, at path: Swift.String) async throws(Fleet::Fleet.Error) -> JSON {
            guard let slug = Fleet::Fleet.Repository.Slug(repository) else { throw .configuration("\(repository) is not owner/name") }
            let location = Fleet::Fleet.Fork.Oracle.Original.location(of: slug)
            let text = try await Fleet.Inventory.text(path, from: location, as: "census's comparison of \(repository)", option: "--comparison")
            let comparison: JSON
            do throws(JSON.Error) {
                comparison = try JSON.parse(text)
            } catch {
                throw .configuration("census's comparison of \(repository) is no JSON: \(error)")
            }
            if let other = Fleet::Fleet.Fork.Oracle.Original.other(in: comparison, than: .init(version)) {
                throw .configuration("census's comparison of \(repository) is with version \(other), and the fork matches \(version)")
            }
            return comparison
        }

        static func compiles(_ repository: Swift.String, matching version: Swift.String, comparison path: Swift.String) async -> Swift.Bool {
            do throws(Fleet::Fleet.Error) {
                let comparison = try await Self.comparison(of: repository, matching: version, at: path)
                return Fleet::Fleet.Fork.Oracle.Original.compiles(in: comparison, on: Fleet.Application.Compose.platformName)
            } catch {
                print("rule codes fork: \(error); whether the original compiles is seen here")
                return false
            }
        }

        static func uncompiled(_ clone: Swift.String, log: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String? {
            try await Self.failure(of: clone, log: log).flatMap { Fleet::Fleet.Fork.Oracle.Original.uncompiled(in: $0, under: clone) }
        }

        static func failure(of clone: Swift.String, log: Swift.String) async throws(Fleet::Fleet.Error) -> Swift.String? {
            let run = try await Fleet.Application.Compose().swift(["build"], in: File.Directory(try Fleet.Application.Compose.path(clone)), log: log)
            tell(run.text)
            if case .exited(code: 0) = run.status { return nil }
            return run.text
        }
    }
#endif
