#if Command
    import Fleet
    import Fleet_Index

    extension Fleet.Index.Writer {
        enum Operand {
            case literal(Swift.UInt64)
            case coded(Swift.UInt64, width: Swift.UInt64? = nil)

            static let array = Self.coded(3)
            static let blob = Self.coded(5)
        }
    }
#endif
