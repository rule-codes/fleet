#if Command
    extension BidirectionalCollection {
        internal func trimmingSuffix(while predicate: (Element) -> Swift.Bool) -> SubSequence {
            var rest = self[...]
            while let last = rest.last, predicate(last) { rest = rest.dropLast() }
            return rest
        }
    }
#endif
