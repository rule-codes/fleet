#if Command
    import JSON
    import Product_Macro
    package import Fleet

    extension Fleet.Readme.Fork {
        @Memberwise
        package struct Original: Sendable, Hashable {
            package let repository: Fleet.Repository.Slug
            @Default(nil)
            package let licence: Swift.String?
            @Default(false)
            package let isTransferred: Swift.Bool
        }
    }

    extension Fleet.Readme.Fork.Original {
        private static let licences: [Swift.String: Swift.String] = [
            "Apache-2.0": "Apache 2.0", "BSD-2-Clause": "BSD", "BSD-3-Clause": "BSD", "CC0-1.0": "CC0", "ISC": "ISC", "MIT": "MIT", "Unlicense": "Unlicense",
            "Zlib": "zlib",
        ]

        package static func location(of repository: Fleet.Repository.Slug) -> Swift.String { "repos/\(repository)" }

        package init(
            json text: Swift.String,
            stated repository: Fleet.Repository.Slug,
            fork: Fleet.Repository.Slug
        ) throws(Fleet.Error) {
            let record: JSON
            do throws(JSON.Error) {
                record = try JSON.parse(text)
            } catch {
                throw .configuration("what GitHub records of \(repository) is not JSON: \(error)")
            }
            guard let name = Swift.String(record["full_name"] as JSON?) else {
                throw .configuration("what GitHub records of \(repository) holds no full_name")
            }
            let isTransferred = name.lowercased() == fork.description.lowercased()
            let licence = Swift.String(record["license"]["spdx_id"] as JSON?).flatMap { Self.licences[$0] }
            self.init(repository: repository, licence: isTransferred ? nil : licence, isTransferred: isTransferred)
        }
    }
#endif
