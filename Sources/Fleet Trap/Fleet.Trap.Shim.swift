#if Command
    internal import Fleet

    extension Fleet.Trap {
        package enum Shim {}
    }

    extension Fleet.Trap.Shim {
        package static func total(in headers: [(name: Swift.String, text: Swift.String)]) -> Swift.Set<Swift.String> {
            let own = Swift.Set(headers.flatMap { owned($0.text) })
            var functions: [Swift.String: Swift.Bool] = [:]
            for header in headers {
                let isLent = header.text.split(whereSeparator: \.isNewline).contains { $0.filter { !$0.isWhitespace } == "#include<math.h>" }
                let known = isLent ? library.subtracting(own) : []
                for line in lines(header.text) where line.contains("(") && line.first != "#" {
                    guard let name = named(line) else { continue }
                    functions["c:\(header.name)@F@\(name)", default: true] = functions["c:\(header.name)@F@\(name)", default: true] && hands(line, known)
                }
            }
            return .init(functions.filter(\.value).map(\.key))
        }

        private static func lines(_ text: Swift.String) -> [Swift.Substring] {
            var whole: [Swift.Substring] = []
            var open: Swift.String?
            for line in text.split(whereSeparator: \.isNewline) {
                let line = line.drop(while: \.isWhitespace)
                guard open != nil || line.contains("(") && line.contains("{") && line.first != "#" else {
                    whole.append(line)
                    continue
                }
                let joined = open.map { "\($0)\n\(line)" } ?? Swift.String(line)
                let isClosed = joined.count { $0 == "{" } <= joined.count { $0 == "}" }
                if isClosed { whole.append(joined[...]) }
                open = isClosed ? nil : joined
            }
            return whole + [open].compactMap { $0.map { Swift.Substring($0) } }
        }

        private static var numbers: Swift.Set<Swift.Substring> { ["float", "double"] }

        private static var results: Swift.Set<Swift.Substring> { numbers.union(["int", "long"]) }

        private static var library: Swift.Set<Swift.String> {
            let functions = builtins.subtracting(["exp10"]).union(["lgamma", "lrint", "llrint", "lround", "llround", "nextafter", "nexttoward"])
            let questions = [
                "isfinite", "isinf", "isnan", "isnormal", "signbit", "isgreater", "isgreaterequal", "isless", "islessequal", "islessgreater", "isunordered",
            ]
            return .init(functions.flatMap { name in ["", "f", "l"].map { name + $0 } } + questions)
        }

        private static func owned(_ text: Swift.String) -> [Swift.String] {
            text.split(whereSeparator: \.isNewline).compactMap { line in
                if line.contains("#") {
                    let words = words(line)
                    return words.first == "define" ? words.dropFirst().first.map(Swift.String.init) : nil
                }
                let head = line.prefix { $0 != "(" }
                let declared = words(head)
                return line.contains("(") && !head.contains("=") && declared.count > 1 && !declared.contains("return") ? declared.last.map(Swift.String.init) : nil
            }
        }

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

        private static func hands(_ line: Swift.Substring, _ library: Swift.Set<Swift.String>) -> Swift.Bool {
            let written = line.filter { !$0.isWhitespace }
            let head = line.prefix { $0 != "(" }
            let inside = line.dropFirst(head.count).dropFirst().prefix { $0 != ")" }
            let between = line.dropFirst(head.count).dropFirst().dropFirst(inside.count).prefix { $0 != "{" }
            let taken = inside.split(separator: ",").map(words)
            guard !(head + inside).contains(where: { ")*{".contains($0) }), !between.contains("*"), let result = words(head).dropLast().last, results.contains(result),
                taken.allSatisfy({ ($0.count == 2 || $0.count == 3 && $0.first == "long") && $0.dropLast().last.map(numbers.contains) == true })
            else { return false }
            let given = taken.compactMap(\.last).joined(separator: ",")
            if library.contains(where: { written.hasSuffix("{return\($0)(\(given));}") }) { return true }
            return numbers.contains(result)
                && builtins.contains { builtin in
                    ["", "f", "l"].contains { written.hasSuffix("{return__builtin_\(builtin)\($0)(\(given));}") }
                }
        }
    }
#endif
