#if Command
    internal import Package_Manager
    internal import Package_Manager_Model
    internal import Product_Macro
    package import Fleet

    extension Fleet.Composition {
        @Memberwise
        package struct Suspect: Swift.Sendable {
            package var line: Swift.String
            package var member: Member
        }
    }

    extension Fleet.Composition {
        package func suspects(in output: Swift.String) -> [Suspect] {
            Log.plain(output).split(separator: "\n").flatMap { line -> [Suspect] in
                if let named = Self.dependency(refusedIn: line) {
                    return members.filter { "\($0.name)" == named.lowercased() }.map { .init(line: Swift.String(line), member: $0) }
                }
                guard let raised = Self.product(raisedIn: line) else { return [] }
                return members.filter { $0.takes(product: raised) }.map { .init(line: Swift.String(line), member: $0) }
            }
        }
    }

    extension Fleet.Composition {
        private static func dependency(refusedIn line: Swift.Substring) -> Swift.Substring? {
            let mark = "error: '"
            guard line.hasPrefix(mark) else { return nil }
            let name = line.dropFirst(mark.count).prefix { $0 != "'" }
            return !name.isEmpty && line.dropFirst(mark.count).dropFirst(name.count).hasPrefix("': ") ? name : nil
        }

        private static func product(raisedIn line: Swift.Substring) -> Swift.Substring? {
            guard let start = line.firstRange(of: "error: The package product '") else { return nil }
            let named = line[start.upperBound...]
            guard let end = named.firstRange(of: "' requires minimum platform version ") else { return nil }
            let name = named[..<end.lowerBound]
            let kind = "-product"
            guard !name.isEmpty else { return nil }
            return name.count > kind.count && name.hasSuffix(kind) ? name.dropLast(kind.count) : name
        }
    }

    extension Fleet.Composition.Member {
        func takes(product name: Swift.Substring) -> Swift.Bool {
            manifest.targets.contains { target in
                target.dependencies.contains { dependency in
                    switch dependency {
                    case .product(let product, _): "\(product)" == name
                    case .byName(let product): product == name
                    case .target: false
                    }
                }
            }
        }
    }
#endif
