#if Command
    import Fleet

    extension Fleet.Application.Secrets.Run {
        struct Report {
            var kind = ""
            var what = ""
            var isSecret = false
            var stack: [Frame] = []
            var origin: [Frame] = []
            var allocation: [Frame] = []
        }
    }

    extension Fleet.Application.Secrets.Run.Report {
        typealias Frame = (path: Swift.String, line: Swift.String, function: Swift.String, object: Swift.String, address: Swift.String)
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
                } else if line.hasPrefix("<frame>"), var top = stacks.popLast() {
                    top.append(("", "0", "?", "", ""))
                    stacks.append(top)
                    folder = ""
                } else if let text = Self.text(of: "kind", in: line) {
                    kind = text
                } else if let text = Self.text(of: "what", in: line) {
                    what = text
                } else if Self.text(of: "auxwhat", in: line)?.hasSuffix("was created by a client request") == true {
                    isSecret = true
                } else if var top = stacks.popLast() {
                    if var frame = top.popLast() {
                        if let text = Self.text(of: "dir", in: line) {
                            folder = text
                        } else if let text = Self.text(of: "file", in: line) {
                            frame.path = "\(folder)/\(text)"
                        } else if let text = Self.text(of: "line", in: line) {
                            frame.line = text
                        } else if let text = Self.text(of: "fn", in: line) {
                            frame.function = text
                        } else if let text = Self.text(of: "obj", in: line) {
                            frame.object = text
                        } else if let text = Self.text(of: "ip", in: line) {
                            frame.address = text
                        }
                        top.append(frame)
                    }
                    stacks.append(top)
                }
            }
            stack = stacks.first ?? []
            origin = isSecret ? stacks.last ?? [] : []
            allocation = !isSecret && stacks.count > 1 ? stacks.last ?? [] : []
        }

        private static func text(of tag: Swift.String, in line: Swift.Substring) -> Swift.String? {
            guard line.hasPrefix("<\(tag)>"), line.hasSuffix("</\(tag)>") else { return nil }
            return [("&lt;", "<"), ("&gt;", ">"), ("&quot;", "\""), ("&apos;", "'"), ("&amp;", "&")]
                .reduce(Swift.String(line.dropFirst(tag.count + 2).dropLast(tag.count + 3))) { $0.replacing($1.0, with: $1.1) }
        }

        var isMark: Swift.Bool {
            guard kind == "ClientCheck", isSecret, !origin.isEmpty, origin.count == stack.count else { return false }
            return zip(origin, stack).allSatisfy { ($0.path, $0.line, $0.function) == ($1.path, $1.line, $1.function) }
        }

        var isLeak: Swift.Bool { kind.hasPrefix("Leak_") }

        var isDestroy: Swift.Bool {
            guard kind == "UninitCondition", !isSecret, let found = stack.first, found.path.hasSuffix("/<compiler-generated>") else { return false }
            return found.function.hasPrefix("$s") && (found.function.hasSuffix("wxx") || found.function.hasSuffix("WOh"))
        }

        var isRuntime: Swift.Bool {
            guard kind.hasPrefix("Uninit"), !isSecret, let found = stack.first, found.object.contains("/libswiftCore.") else { return false }
            return allocation.contains { $0.function.contains("MetadataAllocator") }
        }

        private static func isShim(_ frame: Frame) -> Swift.Bool { frame.path.hasSuffix("/CPU Shims/include/secret.h") }

        private static func isTest(_ frame: Frame) -> Swift.Bool { frame.path.contains("/Tests/") }

        static func callers(_ request: [Frame]) -> [Frame] {
            guard let first = request.first, request.dropFirst().first?.address == first.address else { return request }
            return Swift.Array(request.dropFirst())
        }

        static let unlined = "an unnamed line of "

        static func symbol(of line: Swift.String) -> Swift.String? {
            line.hasPrefix(unlined) ? Swift.String(line.dropFirst(unlined.count)) : nil
        }

        static func named(_ line: Swift.String, _ names: [Swift.String: Swift.String]) -> Swift.String {
            symbol(of: line).map { unlined + (names[$0] ?? $0) } ?? line
        }

        static func place(_ stack: [Frame]) -> (line: Swift.String, function: Swift.String)? {
            let stack = stack.prefix { !isTest($0) }
            guard let index = stack.firstIndex(where: { ($0.path.contains("/Sources/") || $0.path.hasSuffix("/???")) && !isShim($0) && $0.line != "0" }) else {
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
