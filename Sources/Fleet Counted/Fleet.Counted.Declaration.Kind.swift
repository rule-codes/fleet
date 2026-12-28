#if Command
    internal import Fleet

    extension Fleet.Counted.Declaration {
        package enum Kind: Sendable, Hashable {
            case initializer
            case staticFunction
            case staticProperty
            case instanceFunction
            case instanceProperty
            case enumCase
            case freeFunction
            case instanceSubscript
            case staticSubscript
            case infixOperator
            case prefixOperator
            case postfixOperator
        }
    }
#endif
