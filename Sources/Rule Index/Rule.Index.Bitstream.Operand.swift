#if Command
    internal import Rule

    extension Rule.Index.Bitstream {
        enum Operand {
            case literal(Swift.UInt64)
            case fixed(Swift.UInt64)
            case variable(Swift.UInt64)
            case array
            case blob
        }
    }
#endif
