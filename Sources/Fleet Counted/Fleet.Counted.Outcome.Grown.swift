#if Command
    package import Fleet

    extension Fleet.Counted.Outcome {
        package struct Grown: Sendable, Hashable {
            package var amounts: [Amounts]

            package init(_ amounts: [Amounts] = []) {
                self.amounts = amounts
            }
        }
    }

    extension Fleet.Counted.Outcome.Grown {
        package var pair: (small: Amounts, large: Amounts)? {
            guard amounts.count > 1 else { return nil }
            let first = (small: amounts[0], large: amounts[1])
            guard amounts.count > 2, first.large.isPastLinear(from: first.small) else { return first }
            guard first.large.instructions == nil || amounts[2].instructions != nil else { return first }
            return (small: amounts[1], large: amounts[2])
        }

        package mutating func lower(to again: Self) {
            for (index, other) in zip(amounts.indices, again.amounts) where other.size == amounts[index].size {
                amounts[index] = .init(
                    size: amounts[index].size,
                    calls: Swift.min(amounts[index].calls, other.calls),
                    bytes: Swift.min(amounts[index].bytes, other.bytes),
                    instructions: amounts[index].instructions
                )
            }
        }

        package mutating func take(instructions: [Swift.Int: Swift.Int]) {
            for index in amounts.indices { amounts[index].instructions = instructions[amounts[index].size] }
        }
    }
#endif
