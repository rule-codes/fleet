#if Command
    import JSON
    import Fleet

    extension Fleet.Application.Release {
        struct Record: Swift.Sendable {
            let head: Swift.String
            let symbols: [Symbol]
        }
    }

    extension Fleet.Application.Release.Record {
        static let types: Swift.Set<Swift.String> = ["struct", "enum", "class", "actor", "protocol", "typealias", "associatedtype"]

        init(_ text: Swift.String, of repository: Swift.String) throws(Fleet::Fleet.Error) {
            let document: JSON
            do throws(JSON.Error) {
                document = try JSON.parse(text)
            } catch {
                throw .configuration("the interface record of \(repository) is not JSON: \(error)")
            }
            guard let symbols = document["symbols"].array else { throw .configuration("the interface record of \(repository) holds no symbols") }
            self.init(
                head: Swift.String(document["head"]),
                symbols: symbols.filter { Swift.String($0["module"]) != "Package.swift" }.map { symbol in
                    Symbol(
                        module: Swift.String(symbol["module"]),
                        kind: Swift.String(symbol["kind"]),
                        name: Swift.String(symbol["name"]),
                        declaration: Swift.String(symbol["declaration"]),
                        conformances: (symbol["conformances"].array ?? []).map { Swift.String($0) }
                    )
                }
            )
        }
    }
#endif
