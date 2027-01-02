#if Command
    internal import Fleet

    extension Fleet.Required.Holding {
        static let equality: Swift.Set<Swift.String> = ["s:SQ", "s:SH"]
        static let order = equality.union(["s:SL"])
        static let keyed = equality.union(["s:ST", "s:Sl"])
        static let indexed = keyed.union(["s:SK", "s:Sk"])

        static let refined: [Swift.String: Swift.Set<Swift.String>] = [
            "s:SH": ["s:SQ"], "s:SL": ["s:SQ"], "s:Sl": ["s:ST"], "s:SK": ["s:Sl", "s:ST"], "s:Sk": ["s:SK", "s:Sl", "s:ST"],
        ]

        static func library(_ name: Swift.String) -> Swift.Set<Swift.String>? {
            switch name {
            case "Array", "ContiguousArray", "ArraySlice": indexed
            case "Dictionary", "Set": keyed
            case "String", "Substring": indexed.union(order)
            case "Character", "Int", "Int8", "Int16", "Int32", "Int64", "UInt", "UInt8", "UInt16", "UInt32", "UInt64", "Double", "Float": order
            case "Bool": equality
            default: nil
            }
        }
    }
#endif
