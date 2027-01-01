#if Command
    import Fleet

    extension Fleet.Application.Secrets.Run {
        struct Report {
            var kind = ""
            var what = ""
            var isSecret = false
            var stack: [Frame] = []
            var origin: [Frame] = []
        }
    }

    extension Fleet.Application.Secrets.Run.Report {
        typealias Frame = (path: Swift.String, line: Swift.String, function: Swift.String)
    }

    extension Fleet.Application.Secrets.Run.Report {
        init(_ error: Swift.Substring) {
            self.init()
            var stacks: [[Frame]] = []
            var folder = ""
            for line in error.split(separator: "\n") {
                let line = line.drop { $0 == " " }
                if line.hasPrefix("<stack>") {
                    stacks.append([])
                } else if line.hasPrefix("<frame>"), let last = stacks.indices.last {
                    stacks[last].append(("", "0", "?"))
                    folder = ""
                } else if let text = Self.text(of: "kind", in: line) {
                    kind = text
                } else if let text = Self.text(of: "what", in: line) {
                    what = text
                } else if Self.text(of: "auxwhat", in: line)?.hasSuffix("was created by a client request") == true {
                    isSecret = true
                } else if let last = stacks.indices.last, let frame = stacks[last].indices.last {
                    if let text = Self.text(of: "dir", in: line) {
                        folder = text
                    } else if let text = Self.text(of: "file", in: line) {
                        stacks[last][frame].path = "\(folder)/\(text)"
                    } else if let text = Self.text(of: "line", in: line) {
                        stacks[last][frame].line = text
                    } else if let text = Self.text(of: "fn", in: line) {
                        stacks[last][frame].function = text
                    }
                }
            }
            stack = stacks.first ?? []
            origin = isSecret ? stacks.last ?? [] : []
        }

        private static func text(of tag: Swift.String, in line: Swift.Substring) -> Swift.String? {
            guard line.hasPrefix("<\(tag)>"), line.hasSuffix("</\(tag)>") else { return nil }
            return [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"), ("&amp;", "&")]
                .reduce(Swift.String(line.dropFirst(tag.count + 2).dropLast(tag.count + 3))) { $0.replacing($1.0, with: $1.1) }
        }

        var isMark: Swift.Bool {
            guard kind == "ClientCheck", isSecret, let made = origin.first, let found = stack.first else { return false }
            return Self.isShim(made) && made.path == found.path && made.line == found.line
        }

        private static func isShim(_ frame: Frame) -> Swift.Bool { frame.path.hasSuffix("/CPU Shims/include/secret.h") }

        private static func isTest(_ frame: Frame) -> Swift.Bool { frame.path.contains("/Tests/") }

        static let unlined = "in "

        static func symbol(of line: Swift.String) -> Swift.String? {
            line.hasPrefix(unlined) ? Swift.String(line.dropFirst(unlined.count)) : nil
        }

        static func named(_ line: Swift.String, _ names: [Swift.String: Swift.String]) -> Swift.String {
            symbol(of: line).map { unlined + (names[$0] ?? $0) } ?? line
        }

        static func place(_ stack: [Frame]) -> (line: Swift.String, function: Swift.String)? {
            let stack = stack.prefix { !isTest($0) }
            guard let index = stack.firstIndex(where: { ($0.path.contains("/Sources/") || $0.path.hasSuffix("/???")) && !isShim($0) && $0.line != "0" }) else {
                // Valgrind 3.22 leaves out the frames a mark was inlined through: only the function is known, with the header's line
                guard let shim = stack.first, isShim(shim), shim.function.hasPrefix("$s") else { return nil }
                return (unlined + shim.function, shim.function)
            }
            let function = stack[index...].first { $0.function.hasPrefix("$s") } ?? stack[index]
            return ("\(Fleet.Application.Hidden.relative(stack[index].path)):\(stack[index].line)", function.function)
        }

        static func caller(_ stack: [Frame]) -> Swift.String? {
            stack.first(where: isTest).map { frame in
                "Tests/\(frame.path.split(separator: "/Tests/").last ?? ""):\(frame.line)"
            }
        }
    }
#endif
