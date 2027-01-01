#if Command
    import File_System
    internal import Package_Manager
    internal import Path
    package import Package_Manager_Model
    internal import Product_Macro
    package import Fleet

    extension Fleet.Composition {
        @Memberwise
        package struct Failure: Swift.Sendable, Swift.Equatable {
            package var member: Package.Name
            package var inTests: Swift.Bool
            package var message: Swift.String
        }
    }

    extension Fleet.Composition.Failure {
        package static let crash = "the compiler crashed on "
        package static let unread = "the compiler failed without an error that could be read, on "

        package var isCrash: Swift.Bool { message.hasPrefix(Self.crash) }
    }

    extension Fleet.Composition {
        package func failures(in output: Swift.String, root: Swift.String) -> [Failure] {
            var found: [Package.Name: Failure] = [:]
            var unread: [Package.Name: Failure] = [:]
            let lines = Log.plain(output).split(separator: "\n").map(Self.located)
            for index in lines.indices {
                if let (path, rest) = Self.error(at: index, in: lines) {
                    guard let file = File.Path(checking: path), let (member, inside) = self.member(of: file, root: root), found[member.name] == nil else {
                        continue
                    }
                    let message = "\(member.name)/\(inside)\(rest)"
                    found[member.name] = .init(member: member.name, inTests: member.isTest(inside), message: message)
                } else if let path = Self.path(inCommand: lines[index]) {
                    guard let file = File.Path(checking: path), let (member, inside) = self.member(of: file, root: root), found[member.name] == nil else {
                        continue
                    }
                    if let reason = Self.reason(ofCrashAfter: lines[..<index], before: lines[index...]) {
                        let message = "\(Failure.crash)\(member.name)/\(inside): \(reason)"
                        found[member.name] = .init(member: member.name, inTests: member.isTest(inside), message: message)
                    } else if unread[member.name] == nil {
                        let message = "\(Failure.unread)\(member.name)/\(inside)"
                        unread[member.name] = .init(member: member.name, inTests: member.isTest(inside), message: message)
                    }
                }
            }
            found.merge(unread) { named, _ in named }
            return found.values.sorted { "\($0.member)" < "\($1.member)" }
        }

        func member(of path: File.Path, root: Swift.String) -> (Member, Swift.String)? {
            for member in members {
                let prefixes = ["\(root)/\(Self.packages)/\(member.name)/", "\(member.checkout.path)/"]
                guard let prefix = prefixes.first(where: path.string.hasPrefix) else { continue }
                return (member, Swift.String(path.string.dropFirst(prefix.count)))
            }
            return nil
        }

        static func path(inCommand line: Swift.Substring) -> Swift.String? {
            guard let command = line.firstRange(of: "swift-frontend -frontend -c ") else { return nil }
            for argument in arguments(line[command.upperBound...]) {
                if argument == "-primary-file" { continue }
                guard argument.hasPrefix("/") else { return nil }
                return argument
            }
            return nil
        }

        static func arguments(_ text: Swift.Substring) -> [Swift.String] {
            var words: [Swift.String] = []
            var word = ""
            var started = false
            var quoted = false
            var escaped = false
            for character in text {
                if escaped {
                    word.append(character)
                    escaped = false
                } else if character == "\\" {
                    escaped = true
                    started = true
                } else if character == "\"" {
                    quoted = !quoted
                    started = true
                } else if character == " " && !quoted {
                    if started { words.append(word) }
                    word = ""
                    started = false
                } else {
                    word.append(character)
                    started = true
                }
            }
            if started { words.append(word) }
            return words
        }

        static func reason(ofCrashAfter earlier: ArraySlice<Swift.Substring>, before later: ArraySlice<Swift.Substring>) -> Swift.String? {
            let before = earlier.suffix(8).reversed().prefix { path(inCommand: $0) == nil }
            if let assertion = before.first(where: { $0.contains("Assertion failed:") }) {
                return Swift.String(assertion.drop { $0 != "A" })
            }
            let after = later.prefix(80)
            if let crash = after.first(where: { $0.contains("Program crashed:") }) {
                let mark = "*** "
                return Swift.String((crash.hasPrefix(mark) ? crash.dropFirst(mark.count) : crash).drop { $0 == " " })
            }
            let signs = ["Stack dump:", "Please submit a bug report", "due to signal", "with signal", "Segmentation fault", "Illegal instruction", "Exception Code:"]
            let shown = [Swift.Array(before), Swift.Array(after)].joined().contains { line in signs.contains { line.contains($0) } }
            return shown ? "swift-frontend crashed" : nil
        }

        static func located(_ line: Swift.Substring) -> Swift.Substring {
            let mark = "error: "
            guard line.hasPrefix(mark + "/"), !line.contains(": error: ") else { return line }
            let digit = { (character: Swift.Character) in character.isASCII && character.isNumber }
            let text = line.dropFirst(mark.count)
            for index in text.indices where text[index] == ":" {
                let numbers = text[text.index(after: index)...].prefix { digit($0) || $0 == ":" }
                let parts = numbers.split(separator: ":", omittingEmptySubsequences: false)
                guard parts.count == 2, parts.allSatisfy({ !$0.isEmpty }), numbers.endIndex < text.endIndex, text[numbers.endIndex] == " " else { continue }
                return "\(text[..<numbers.endIndex]): \(mark)\(text[numbers.endIndex...].dropFirst())"
            }
            return line
        }

        static func error(at index: Swift.Int, in lines: [Swift.Substring]) -> (path: Swift.String, rest: Swift.String)? {
            let line = lines[index]
            if let path = path(inError: line) { return (path, Swift.String(line.dropFirst(path.count))) }
            guard line.hasPrefix("macro expansion "), let error = line.firstRange(of: ": error: ") else { return nil }
            for following in lines.dropFirst(index).dropFirst() {
                let text = following.drop { $0 == " " || $0 == "|" }
                guard text.hasPrefix("`- ") else { return nil }
                let note = text.dropFirst(3)
                guard note.hasPrefix("/"), let mark = note.firstRange(of: ": note: expanded code originates here") else { continue }
                let place = note[..<mark.lowerBound]
                guard let path = path(placed: place) else { return nil }
                return (path, Swift.String(place.dropFirst(path.count) + line[error.lowerBound...]))
            }
            return nil
        }

        package static func path(inError line: Swift.Substring) -> Swift.String? {
            guard line.hasPrefix("/"), let error = line.firstRange(of: ": error: ") else { return nil }
            return path(placed: line[..<error.lowerBound])
        }

        static func path(placed place: Swift.Substring) -> Swift.String? {
            var head = place
            for _ in 0..<2 {
                guard let colon = head.lastIndex(of: ":"),
                    !head[head.index(after: colon)...].isEmpty,
                    head[head.index(after: colon)...].allSatisfy({ $0.isASCII && $0.isNumber })
                else { return nil }
                head = head[..<colon]
            }
            return Swift.String(head)
        }
    }

    extension Fleet.Composition.Member {
        package func isTest(_ inside: Swift.String) -> Swift.Bool {
            if inside.hasPrefix("\(Fleet.Composition.testable)/") { return true }
            return manifest.targets.contains { target in
                target.kind == .test && inside.hasPrefix("\(target.path?.string ?? "Tests/\(target.name)")/")
            }
        }

        package var dependencies: Swift.Set<Swift.String> {
            Swift.Set(manifest.dependencies.map { "\($0.identity)".lowercased() })
        }
    }

    extension Fleet.Composition {
        package static func dependents(of names: Swift.Set<Package.Name>, among members: [Member]) -> [Package.Name] {
            var reached = Swift.Set(names.map { "\($0)" })
            var found: [Package.Name] = []
            var grew = true
            while grew {
                grew = false
                for member in members where !reached.contains("\(member.name)") {
                    guard !member.dependencies.isDisjoint(with: reached) else { continue }
                    reached.insert("\(member.name)")
                    found.append(member.name)
                    grew = true
                }
            }
            return found.sorted { "\($0)" < "\($1)" }
        }
    }

    extension Fleet.Composition {
        package static func layers(of members: [Fleet.Composition.Member]) -> [[Package.Name]] {
            let names = Swift.Set(members.map { "\($0.name)" })
            var unit: [Swift.String: Swift.Set<Swift.String>] = [:]
            for loop in loops(among: members) {
                let set = Swift.Set(loop.members.map { "\($0)" })
                for name in set { unit[name] = set }
            }
            var needs: [Swift.String: Swift.Set<Swift.String>] = [:]
            for member in members {
                let own = unit["\(member.name)"] ?? ["\(member.name)"]
                needs["\(member.name)", default: []].formUnion(member.dependencies.intersection(names).subtracting(own))
            }
            for (name, own) in unit {
                let shared = needs.filter { own.contains($0.key) }.values.reduce(into: Swift.Set<Swift.String>()) { $0.formUnion($1) }
                needs[name] = shared
            }
            var depths: [Swift.String: Swift.Int] = [:]
            func depth(_ name: Swift.String) -> Swift.Int {
                if let known = depths[name] { return known }
                let found = needs[name]?.map { depth($0) &+ 1 }.max() ?? 0
                depths[name] = found
                return found
            }
            let sorted = members.sorted { "\($0.name)" < "\($1.name)" }
            let layered = Dictionary(grouping: sorted) { depth("\($0.name)") }
            return layered.sorted { $0.key < $1.key }.map { $0.value.map(\.name) }
        }
    }
#endif
