#if Command
    internal import Fleet

    extension Fleet.Index.Bitstream {
        enum Operand {
            case literal(Swift.UInt64)
            case fixed(Swift.UInt64)
            case variable(Swift.UInt64)
            case array
            case blob
        }
    }
#endif
