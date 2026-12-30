#if Command
    package import Fleet

    extension Fleet.Readme {
        static let covered: Swift.String = "Besides its own tests, this package is covered by "

        static let uncovered: Swift.String = "Only this package's own tests cover it: "

        static func isCoverage(_ line: Swift.Substring) -> Swift.Bool {
            line.hasPrefix(covered) || line.hasPrefix(uncovered)
        }

        package static func coverage(of row: Fleet.Inventory.Row?, suites: [Suite]) -> Swift.String? {
            guard !suites.isEmpty else {
                return row?.kind == "standard" ? "\(uncovered)no public test program and no public test data does." : nil
            }
            let kinds = [("the public test program", "the public test programs", true), ("the public test data of", "the public test data of", false)]
                .compactMap { one, more, isProgram in
                    let names = suites.filter { $0.isProgram == isProgram }.map(\.name)
                    return names.isEmpty ? nil : "\(names.count == 1 ? one : more) \(joined(names))"
                }
            return "\(covered)\(kinds.joined(separator: ", and by "))."
        }
    }
#endif
