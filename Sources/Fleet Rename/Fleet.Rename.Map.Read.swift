#if Command
    package import Fleet

    extension Fleet.Rename.Map {
        package struct Read: Sendable, Hashable {
            package var path: Swift.String
            package var line: Swift.Int
            package var column: Swift.Int
            package var name: Swift.String
            package var through: Swift.String
        }
    }

    extension Fleet.Rename.Map {
        package func reads(in log: Swift.String) -> [Fleet.Rename.Map.Read] {
            var found: Swift.Set<Fleet.Rename.Map.Read> = []
            for raw in log.split(separator: "\n") {
                let line = Self.plain(raw)
                guard let marker = line.firstRange(of: ": error: "), let quoted = line.firstRange(of: "has no member '") else { continue }
                let place = line[..<marker.lowerBound].split(separator: ":")
                let numbers = place.suffix(2).compactMap { Swift.Int($0) }
                guard place.count >= 3, numbers.count == 2, let row = numbers.first, let column = numbers.last else { continue }
                let name = Swift.String(line[quoted.upperBound...].prefix { $0 != "'" })
                let said = line[marker.upperBound..<quoted.lowerBound]
                for (type, member) in members where member.labels.contains(name) && said.filter({ !$0.isWhitespace }).contains("'\(type)'") {
                    let path = place.dropLast(2).joined(separator: ":")
                    found.insert(.init(path: path, line: row, column: column, name: name, through: member.call))
                }
            }
            return found.sorted { ($0.path, $0.line, $0.column) < ($1.path, $1.line, $1.column) }
        }

        package static func applied(_ reads: [Fleet.Rename.Map.Read], to text: Swift.String) -> Swift.String {
            var lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { Swift.Array($0.utf8) }
            for read in reads.sorted(by: { ($0.line, $0.column) > ($1.line, $1.column) }) where 0 < read.line && read.line <= lines.count {
                let bytes = lines[read.line - 1]
                let member = Swift.Array(".\(read.name)".utf8)
                var start = Swift.max(read.column - 2, 0)
                while start + member.count <= bytes.count {
                    if bytes[start..<start + member.count].elementsEqual(member) {
                        lines[read.line - 1].insert(contentsOf: "\(read.through).".utf8, at: start + 1)
                        break
                    }
                    start += 1
                }
            }
            return lines.map { Swift.String(decoding: $0, as: Swift.UTF8.self) }.joined(separator: "\n")
        }

        private static func plain(_ line: Swift.Substring) -> Swift.String {
            var plain = ""
            var escaped = false
            for character in line {
                if character == "\u{1B}" { escaped = true }
                if !escaped { plain.append(character) }
                if escaped && character == "m" { escaped = false }
            }
            return plain
        }
    }
#endif
