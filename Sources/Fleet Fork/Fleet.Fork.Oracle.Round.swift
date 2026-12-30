#if Command
    internal import Path
    package import Process
    package import Fleet
    import Fleet_Composition

    extension Fleet.Fork.Oracle {
        package enum Round: Swift.Sendable, Swift.Equatable {
            case compiled
            case aside(gaps: [Gap], files: [Swift.String])
            case stopped(Swift.String)
        }
    }

    extension Fleet.Fork.Oracle.Round {
        package init(
            output: Swift.String,
            status: Process.Status,
            roots: [Swift.String: Swift.String],
            tests: Swift.Set<Swift.String> = ["Tests"],
            number: Swift.Int
        ) {
            var gaps: [Fleet.Fork.Oracle.Gap] = []
            var seen: Swift.Set<Fleet.Fork.Oracle.Gap> = []
            var files: [Swift.String] = []
            var outside: Swift.String?
            var first: Swift.String?
            let lines = Fleet.Composition.Log.plain(output).split(separator: "\n")
            for reported in lines {
                let line = Swift.Substring(Fleet.Fork.replacing(": fatal error: ", in: Swift.String(reported), with: ": error: "))
                guard line.contains(": error: ") || line.hasPrefix("error: ") else { continue }
                if first == nil { first = Swift.String(line) }
                guard let place = Self.place(inError: line),
                    let file = Path::Path(checking: place.path), let root = Self.root(of: file, in: roots)
                else { continue }
                let below = place.path.dropFirst(root.key.count + 1)
                let inside = root.value.isEmpty ? Swift.String(below) : "\(root.value)/\(below)"
                guard let slash = inside.firstIndex(of: "/"), tests.contains(Swift.String(inside[..<slash])) else {
                    if outside == nil { outside = "\(inside):\(place.line):\(place.column): error: \(place.message)" }
                    continue
                }
                let gap = Fleet.Fork.Oracle.Gap(
                    kind: .compile,
                    file: Path::Path(checking: inside),
                    line: place.line,
                    column: place.column,
                    symbol: Self.symbol(in: place.message),
                    message: place.message,
                    round: number
                )
                guard seen.insert(gap).inserted else { continue }
                gaps.append(gap)
                if !files.contains(inside) { files.append(inside) }
            }
            self =
                if let outside {
                    .stopped(outside)
                } else if !files.isEmpty {
                    .aside(gaps: gaps, files: files)
                } else if status == .exited(code: 0) {
                    .compiled
                } else {
                    .stopped(first ?? Self.unexplained(status, lines))
                }
        }

        private static func unexplained(_ status: Process.Status, _ lines: [Swift.Substring]) -> Swift.String {
            let end =
                switch status {
                case .exited(let code): "exit status \(code)"
                case .signaled(let signal): "killed by signal \(signal)"
                case .stopped(let signal): "stopped by signal \(signal)"
                }
            let last = lines.filter { !$0.allSatisfy(\.isWhitespace) }.suffix(15)
            let quoted = last.isEmpty ? "it wrote nothing" : "its output ends:\n" + last.joined(separator: "\n")
            return "the build failed (\(end)) and its output names no error; \(quoted)"
        }

        private static func root(
            of path: Path::Path,
            in roots: [Swift.String: Swift.String]
        ) -> (key: Swift.String, value: Swift.String)? {
            let path = path.string
            var end = path.endIndex
            while let slash = path[..<end].lastIndex(of: "/") {
                let key = Swift.String(path[..<slash])
                if let value = roots[key] { return (key, value) }
                end = slash
            }
            return nil
        }

        static func place(
            inError line: Swift.Substring
        ) -> (path: Swift.String, line: Swift.Int, column: Swift.Int, message: Swift.String)? {
            line.hasPrefix("error: ") ? place(in: line.dropFirst("error: ".count), before: " ") : place(in: line, before: ": error: ")
        }

        private static func place(
            in text: Swift.Substring,
            before mark: Swift.String
        ) -> (path: Swift.String, line: Swift.Int, column: Swift.Int, message: Swift.String)? {
            guard text.hasPrefix("/") else { return nil }
            var path = ""
            var rest = text
            while let colon = rest.firstRange(of: ":") {
                path += rest[..<colon.lowerBound]
                rest = rest[colon.upperBound...]
                let line = rest.prefix { $0.isASCII && $0.isNumber }
                let after = rest.dropFirst(line.count)
                let column = after.dropFirst().prefix { $0.isASCII && $0.isNumber }
                let message = after.dropFirst().dropFirst(column.count)
                if after.hasPrefix(":"), message.hasPrefix(mark), let line = Swift.Int(line), let column = Swift.Int(column) {
                    return (path, line, column, Swift.String(message.dropFirst(mark.count)))
                }
                path += ":"
            }
            return nil
        }

        static func symbol(in message: Swift.String) -> Swift.String {
            guard let open = message.firstIndex(of: "'") else { return "" }
            let rest = message[message.index(after: open)...]
            guard let close = rest.firstIndex(of: "'") else { return "" }
            return Swift.String(rest[..<close])
        }
    }
#endif
