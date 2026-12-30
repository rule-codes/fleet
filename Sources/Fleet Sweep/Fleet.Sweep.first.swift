#if Command
    internal import Cardinal
    internal import Fleet

    extension Fleet.Sweep {
        static func first<Elements: Swift.Collection>(_ most: Swift.Int, of elements: Elements) -> Elements.SubSequence {
            elements.prefix(Cardinal(UInt(clamping: most)))
        }

        static func last<Elements: Swift.BidirectionalCollection>(_ most: Swift.Int, of elements: Elements) -> Elements.SubSequence {
            elements.suffix(Cardinal(UInt(clamping: most)))
        }
    }
#endif
