#if Command
    internal import Cardinal
    internal import Product_Macro
    package import Fleet

    extension Fleet.Standard {
        @Memberwise
        package struct Evidence {
            package let declared: Swift.Set<Swift.String>
            package let tests: [Swift.String]
            @Default([])
            package let passed: Swift.Set<Swift.String>
            @Default([:])
            package let executed: [Shown: [Swift.String: Swift.Int]]
            @Default([])
            package let closed: Swift.Set<Swift.String>
        }
    }

    extension Fleet.Standard.Evidence {
        package static func plain(_ name: Swift.String) -> Swift.String { name.filter { $0 != "`" } }

        package static func function(_ demangled: Swift.String) -> Swift.String {
            var text = Swift.Substring(plain(demangled))
            while let inside = text.firstRange(of: " in ") { text = text[inside.upperBound...] }
            if let initial = text.firstRange(of: "initialization expression of ") { text = text[initial.upperBound...] }
            var name = ""
            var opened = Cardinal.zero
            var closed = Cardinal.zero
            for character in text.prefix(while: { $0 != "(" }) {
                if character == "<" { opened = opened.add.saturating(.one) }
                if opened == closed { name.append(character) }
                if character == ">" { closed = closed.add.saturating(.one) }
            }
            let head = name.split(separator: " ").last.map(Swift.String.init) ?? name
            return head + text.drop { $0 != "(" }
        }

        package static func holds(_ name: Swift.String, _ cited: Swift.String) -> Swift.Bool {
            guard name.hasPrefix(cited) else { return false }
            let next = name.dropFirst(cited.count).first
            return next == nil || next == "." || next == "("
        }

        package func named(_ test: Swift.String) -> [Swift.String] {
            if tests.contains(test) { return [test] }
            let test = Self.plain(test)
            return tests.filter { id in
                let plain = Self.plain(id)
                var name = Swift.Substring(plain)
                if plain.hasSuffix(")"), let open = plain.lastIndex(of: "(") { name = plain[..<open] }
                return name == test || name.hasSuffix("/" + test) || name.hasSuffix("." + test)
            }
        }

        package func isDeclared(_ code: Swift.String) -> Swift.Bool {
            declared.contains { Self.holds($0, Self.plain(code)) }
        }

        package func isReached(by shown: Fleet.Standard.Shown) -> Swift.Bool {
            executed[shown]?.contains { name, count in count > 0 && declared.contains { Self.holds(name, Swift.String($0.prefix { $0 != "(" })) } } == true
        }

        package func isRun(_ code: Swift.String, by shown: Fleet.Standard.Shown) -> Swift.Bool {
            let counts = executed[shown]?.filter { Self.holds($0.key, Self.plain(code)) }
            return counts?.isEmpty != false || counts?.values.contains { $0 > 0 } == true
        }
    }
#endif
