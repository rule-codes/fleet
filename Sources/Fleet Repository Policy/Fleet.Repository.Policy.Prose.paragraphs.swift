#if Command
    import Fleet

    extension Fleet.Repository.Policy.Prose {
        static func paragraphs(of text: Swift.String) -> [Swift.String] {
            var paragraphs: [Swift.String] = []
            var current: [Swift.Substring] = []
            var fenced = false
            func close() {
                if !current.isEmpty { paragraphs.append(current.joined(separator: " ")) }
                current = []
            }
            for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
                let body = line.drop { $0 == " " || $0 == "\t" }
                if body.hasPrefix("```") {
                    fenced = !fenced
                    close()
                    continue
                }
                if fenced { continue }
                if body.isEmpty {
                    close()
                    continue
                }
                if body.hasPrefix("-") || body.hasPrefix("#") || body.hasPrefix(">") != (current.first?.hasPrefix(">") ?? false) {
                    close()
                }
                current.append(body.hasPrefix(">") && !current.isEmpty ? body.drop { $0 == ">" || $0 == " " } : body)
            }
            close()
            return paragraphs
        }
    }
#endif
