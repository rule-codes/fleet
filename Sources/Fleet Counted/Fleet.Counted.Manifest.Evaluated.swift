#if Command
    import JSON
    import Fleet

    extension Fleet.Counted.Manifest {
        struct Evaluated {
            let text: Swift.String
        }
    }

    extension Fleet.Counted.Manifest.Evaluated {
        init?(_ dump: Swift.String) {
            let package: JSON
            do throws(JSON.Error) { package = try JSON.parse(dump) } catch { return nil }
            guard let name = Swift.String(package["name"] as JSON?) else { return nil }
            func rows(_ key: Swift.String) -> [JSON] { package[key].array ?? [] }
            let fields = [
                "name: \(name.debugDescription)",
                "products: \(Self.list(rows("products").compactMap(Self.product)))",
                "traits: \(Self.list(rows("traits").compactMap(Self.trait)))",
                "dependencies: \(Self.list(rows("dependencies").compactMap(Self.dependency)))",
                "targets: \(Self.list(rows("targets").compactMap(Self.target)))",
            ]
            self.init(text: "let package = Package(\(fields.joined(separator: ", ")))\n")
        }

        private static func list(_ elements: [Swift.String]) -> Swift.String { "[\(elements.joined(separator: ", "))]" }

        private static func texts(_ row: JSON) -> Swift.String {
            list((row.array ?? []).compactMap { Swift.String($0 as JSON?)?.debugDescription })
        }

        private static func product(_ row: JSON) -> Swift.String? {
            guard let name = Swift.String(row["name"] as JSON?), let linkage = row["type"]["library"].array?.first else { return nil }
            let type = Swift.String(linkage) == "dynamic" ? "type: .dynamic, " : ""
            return ".library(name: \(name.debugDescription), \(type)targets: \(texts(row["targets"])))"
        }

        private static func trait(_ row: JSON) -> Swift.String? {
            Swift.String(row["name"] as JSON?).map { ".trait(name: \($0.debugDescription))" }
        }

        private static func dependency(_ row: JSON) -> Swift.String? {
            let remote = row["sourceControl"].array?.first?["location"]["remote"].array?.first
            return remote.flatMap { Swift.String($0["urlString"] as JSON?) }.map { ".package(url: \($0.debugDescription))" }
        }

        private static func target(_ row: JSON) -> Swift.String? {
            guard let name = Swift.String(row["name"] as JSON?), let kind = Swift.String(row["type"] as JSON?),
                let declared = ["regular": ".target", "test": ".testTarget"][kind]
            else { return nil }
            let path = Swift.String(row["path"] as JSON?).map { "path: \($0.debugDescription), " } ?? ""
            let settings = list((row["settings"].array ?? []).compactMap(setting))
            return "\(declared)(name: \(name.debugDescription), \(path)exclude: \(texts(row["exclude"])), swiftSettings: \(settings))"
        }

        private static func setting(_ row: JSON) -> Swift.String? {
            guard Swift.String(row["tool"]) == "swift", let stated = row["kind"].object?.first(where: { Fleet.Counted.Manifest.kept.contains($0.key) }) else { return nil }
            let value = Swift.String(stated.value["_0"])
            guard value != "nonisolated" else { return nil }
            let argument =
                switch stated.key {
                case "defaultIsolation": "\(value).self"
                case "interoperabilityMode": ".\(value)"
                case "swiftLanguageMode": ".version(\(value.debugDescription))"
                default: value.debugDescription
                }
            return ".\(stated.key)(\([argument, condition(row["condition"])].compactMap(\.self).joined(separator: ", ")))"
        }

        private static let platforms = [
            "macos": "macOS", "ios": "iOS", "tvos": "tvOS", "watchos": "watchOS", "visionos": "visionOS", "maccatalyst": "macCatalyst", "driverkit": "driverKit",
        ]

        private static func condition(_ row: JSON) -> Swift.String? {
            let names = (row["platformNames"].array ?? []).map { Swift.String($0) }.map { ".\(platforms[$0] ?? $0)" }
            let configuration = Swift.String(row["config"] as JSON?).map { "configuration: .\($0)" }
            let stated = [names.isEmpty ? nil : "platforms: \(list(names))", configuration].compactMap(\.self)
            return stated.isEmpty ? nil : ".when(\(stated.joined(separator: ", ")))"
        }
    }
#endif
