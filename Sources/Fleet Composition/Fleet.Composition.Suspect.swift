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
                if let named = line.firstMatch(of: #/^error: '([^']+)': /#) {
                    return members.filter { "\($0.name)" == named.1.lowercased() }.map { .init(line: Swift.String(line), member: $0) }
                }
                guard let raised = line.firstMatch(of: #/error: The package product '(.+?)(?:-product)?' requires minimum platform version /#) else { return [] }
                return members.filter { $0.takes(product: raised.1) }.map { .init(line: Swift.String(line), member: $0) }
            }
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
