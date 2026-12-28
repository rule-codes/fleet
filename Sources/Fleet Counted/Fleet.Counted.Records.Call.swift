#if Command
    internal import Fleet
    import SwiftSyntax

    extension Fleet.Counted.Records {
        struct Call {
            let callee: Swift.String
            let arguments: [(label: Swift.String?, value: ExprSyntax)]
            let functions: [Function]
            let text: Swift.String
        }
    }

    extension Fleet.Counted.Records.Call {
        func name(through helpers: [Swift.String: Fleet.Counted.Records.Helper]) -> ExprSyntax? {
            if callee == "record" { return arguments.first.flatMap { $0.label == nil ? $0.value : nil } }
            guard let helper = helpers[callee] else { return nil }
            if let label = helper.label { return arguments.first { $0.label == label }?.value }
            guard arguments.indices.contains(helper.place), arguments[helper.place].label == nil else { return nil }
            return arguments[helper.place].value
        }

        func isPassing(_ argument: ExprSyntax, on helpers: [Swift.String: Fleet.Counted.Records.Helper]) -> Swift.Bool {
            guard let names = Fleet.Counted.Records.Reader.identifiers(in: argument) else { return false }
            return functions.contains { function in
                helpers[function.name].map { helper in
                    function.parameters.indices.contains(helper.place) && names == [function.parameters[helper.place].name]
                } ?? false
            }
        }
    }
#endif
