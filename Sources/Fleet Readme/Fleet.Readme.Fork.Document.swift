#if Command
    import Product_Macro
    internal import Fleet
    internal import Fleet_Fork

    extension Fleet.Readme.Fork {
        @Memberwise
        package struct Document: Sendable, Hashable {
            package let name: Swift.String
            package let isOurs: Swift.Bool
            package let licences: [Swift.String]
        }
    }

    extension Fleet.Readme.Fork.Document {
        package static func isNamed(_ name: Swift.String) -> Swift.Bool {
            let name = name.uppercased()
            return ["LICENSE", "LICENCE", "UNLICENSE", "COPYING", "NOTICE"].contains { name.hasPrefix($0) } && !name.contains("COMMERCIAL")
        }

        package init(name: Swift.String, text: Swift.String) {
            let licence = Fleet.Fork.Licence(text: text)
            var licences: [Swift.String] = []
            if case .qualifying(let named) = licence, !name.uppercased().hasPrefix("NOTICE") {
                licences = named.split(separator: ",").map { Swift.String($0.drop { $0 == " " }) }
            }
            self.init(name: name, isOurs: licence == .refused("AGPL"), licences: licences)
        }
    }
#endif
