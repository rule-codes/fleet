#if Command
    package import JSON
    import Product_Macro
    internal import Fleet
    import Fleet_Composition

    extension Fleet.Fork {
        @Memberwise
        package struct Traits: Swift.Sendable, Swift.Equatable {
            package var declared: [Swift.String]
            package var enabled: [Swift.String]
            package var tested: [Swift.String]
        }
    }

    extension Fleet.Fork.Traits {
        package init(dump: JSON, tests: [Swift.String] = []) {
            var enables: [Swift.String: [Swift.String]] = [:]
            var declared: [Swift.String] = []
            for trait in dump["traits"].array ?? [] {
                let name = Swift.String(trait["name"])
                enables[name] = (trait["enabledTraits"].array ?? []).map { Swift.String($0) }
                if name != Self.usual { declared.append(name) }
            }
            var enabled: Swift.Set<Swift.String> = []
            var pending = enables[Self.usual] ?? []
            while let name = pending.popLast() {
                if enabled.insert(name).inserted { pending += enables[name] ?? [] }
            }
            let targets = (dump["targets"].array ?? []).filter { Swift.String($0["type"]) == "test" }
            var asked = Swift.Set(targets.flatMap(Self.conditions))
            for text in tests { asked.formUnion(Self.conditions(in: text)) }
            self.init(
                declared: declared.sorted(),
                enabled: enabled.sorted(),
                tested: declared.filter { asked.contains($0) && !enabled.contains($0) }.sorted()
            )
        }

        package static let usual = "default"

        package var isDeclared: Swift.Bool { !declared.isEmpty }

        package var off: [Swift.String] { declared.filter { !enabled.contains($0) } }

        package func enabling(_ traits: [Swift.String]) -> Swift.String {
            let names = (enabled + traits).map(Fleet.Composition.literal).joined(separator: ", ")
            return """

                package.traits = Swift.Set(package.traits.filter { $0.name != "default" } + [.default(enabledTraits: [\(names)])])

                """
        }

        private static func conditions(of json: JSON) -> [Swift.String] {
            if let members = json.object {
                return members.flatMap { member in
                    member.key == "traits" ? (member.value.array ?? []).map { Swift.String($0) } : conditions(of: member.value)
                }
            }
            return (json.array ?? []).flatMap(conditions)
        }

        static func conditions(in source: Swift.String) -> Swift.Set<Swift.String> {
            var names: Swift.Set<Swift.String> = []
            for line in source.split(whereSeparator: \.isNewline) {
                let text = line.drop { $0.isWhitespace }
                guard text.hasPrefix("#if ") || text.hasPrefix("#elseif ") else { continue }
                var word = ""
                var isArgument = false
                for character in text.drop(while: { !$0.isWhitespace }) + " " {
                    if isArgument {
                        isArgument = character != ")"
                    } else if character.isLetter || character.isNumber || character == "_" {
                        word.append(character)
                    } else {
                        if character == "(", !word.isEmpty { isArgument = true } else if !word.isEmpty { names.insert(word) }
                        word = ""
                    }
                }
            }
            return names
        }
    }
#endif
