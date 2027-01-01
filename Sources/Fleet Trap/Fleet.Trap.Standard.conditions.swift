#if Command
    internal import Fleet

    extension Fleet.Trap.Standard {
        static let conditions: [Swift.String: Swift.Set<Swift.String>] =
            [
                "subscript(_:)": ["s:Sl", "s:SM", "s:SK", "s:Sk"],
                "index(after:)": ["s:Sl"],
                "index(_:offsetBy:)": ["s:Sl"],
                "index(_:offsetBy:limitedBy:)": ["s:Sl"],
                "distance(from:to:)": ["s:Sl"],
                "formIndex(after:)": ["s:Sl"],
                "index(before:)": ["s:SK"],
                "formIndex(before:)": ["s:SK"],
                "swapAt(_:_:)": ["s:SM"],
                "insert(_:at:)": ["s:Sm"],
                "remove(at:)": ["s:Sm"],
                "removeSubrange(_:)": ["s:Sm"],
                "replaceSubrange(_:with:)": ["s:Sm"],
                "removeFirst(_:)": ["s:Sm"],
                "removeLast(_:)": ["s:Sm"],
                "advanced(by:)": ["s:Sx", "s:s15InstantProtocolP"],
                "distance(to:)": ["s:Sx"],
                "duration(to:)": ["s:s15InstantProtocolP"],
                "+(_:_:)": ["s:s18AdditiveArithmeticP", "s:s16DurationProtocolP"],
                "-(_:_:)": ["s:s18AdditiveArithmeticP", "s:s16DurationProtocolP"],
                "*(_:_:)": ["s:Sj"],
                "/(_:_:)": ["s:Sz", "s:s16DurationProtocolP"],
                "%(_:_:)": ["s:Sz"],
            ]
    }
#endif
