#if Command
    internal import Fleet

    extension Fleet.Trap {
        package enum Shim {}
    }

    extension Fleet.Trap.Shim {
        package static func total(in headers: [(name: Swift.String, text: Swift.String)]) -> Swift.Set<Swift.String> {
            var functions: [Swift.String: Swift.Bool] = [:]
            for header in headers {
                for line in header.text.split(whereSeparator: \.isNewline) where line.contains("(") && !line.contains("#") {
                    guard let name = named(line) else { continue }
                    functions["c:\(header.name)@F@\(name)", default: true] = functions["c:\(header.name)@F@\(name)", default: true] && hands(line)
                }
            }
            return .init(functions.filter(\.value).map(\.key))
        }

        private static var numbers: Swift.Set<Swift.Substring> { ["float", "double"] }

        private static var builtins: Swift.Set<Swift.Substring> {
            [
                "exp", "exp2", "exp10", "expm1", "log", "log2", "log10", "log1p", "pow", "sqrt", "cbrt", "hypot", "sin", "cos", "tan", "asin",
                "acos", "atan", "atan2", "sinh", "cosh", "tanh", "asinh", "acosh", "atanh", "erf", "erfc", "tgamma", "fabs", "floor", "ceil",
                "trunc", "round", "rint", "nearbyint", "fmod", "remainder", "fmin", "fmax", "fdim", "fma", "copysign",
            ]
        }

        private static func words(_ text: some StringProtocol) -> [Swift.Substring] {
            Swift.Substring(text).split { !($0.isLetter || $0.isNumber || $0 == "_") }
        }

        private static func named(_ line: Swift.Substring) -> Swift.String? {
            words(line.prefix { $0 != "(" }).last.map(Swift.String.init)
        }

        private static func hands(_ line: Swift.Substring) -> Swift.Bool {
            let written = line.filter { !$0.isWhitespace }
            let head = line.prefix { $0 != "(" }
            let inside = line.dropFirst(head.count).dropFirst().prefix { $0 != ")" }
            let between = line.dropFirst(head.count).dropFirst().dropFirst(inside.count).prefix { $0 != "{" }
            let taken = inside.split(separator: ",").map(words)
            guard !(head + inside).contains(where: { ")*{".contains($0) }), !between.contains("*"), words(head).dropLast().last.map(numbers.contains) == true,
                taken.allSatisfy({ ($0.count == 2 || $0.count == 3 && $0.first == "long") && $0.dropLast().last.map(numbers.contains) == true })
            else { return false }
            let given = taken.compactMap(\.last).joined(separator: ",")
            return builtins.contains { builtin in
                ["", "f", "l"].contains { written.hasSuffix("{return__builtin_\(builtin)\($0)(\(given));}") }
            }
        }
    }
#endif
