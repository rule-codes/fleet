#if Command
    import JSON
    import Rule

    extension Rule.Application {
        package struct Issue: Sendable, Hashable {
            package let repository: Swift.String
            package let number: Swift.String
        }
    }

    extension Rule.Application.Issue {
        static func named(in message: Swift.String) -> [Self] {
            message.split { !($0.isLetter || $0.isNumber || "_.-/#".contains($0)) }.compactMap { word in
                let parts = word.split(separator: "#", omittingEmptySubsequences: false)
                guard parts.count == 2 else { return nil }
                let number = parts[1].prefix(while: \.isNumber)
                let path = parts[0].split(separator: "/", omittingEmptySubsequences: false)
                guard !number.isEmpty, path.count == 2, path.allSatisfy({ !$0.isEmpty }) else { return nil }
                return Self(repository: Swift.String(parts[0]), number: Swift.String(number))
            }
        }

        static func linked(in text: Swift.String) -> [Self] {
            var linked: [Self] = []
            var rest = Swift.Substring(text)
            while let host = rest.firstRange(of: "github.com/") {
                rest = rest[host.upperBound...]
                let parts = rest.split(separator: "/", maxSplits: 3, omittingEmptySubsequences: false)
                guard parts.count == 4, parts[2] == "issues", parts.prefix(2).allSatisfy(isName) else { continue }
                let number = parts[3].prefix { $0.isASCII && $0.isNumber }
                if !number.isEmpty { linked.append(Self(repository: "\(parts[0])/\(parts[1])", number: Swift.String(number))) }
            }
            return linked
        }

        private static func isName(_ text: Swift.Substring) -> Swift.Bool {
            !text.isEmpty && text.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || "_.-".contains($0)) }
        }

        static func state(of issue: Self) async -> State {
            let answer = await Rule.Application.Sweep.Claim.gh(
                ["api", "repos/\(issue.repository)/issues/\(issue.number)", "--jq", ".state"]
            )
            if answer.code == 0, let said = answer.out.split(whereSeparator: \.isWhitespace).first, let state = State(rawValue: Swift.String(said)) { return state }
            let address = "https://api.github.com/repos/\(issue.repository)/issues/\(issue.number)"
            do throws(Rule::Rule.Error) {
                let read = try await Rule.Application.Compose.blocking { () throws(Rule::Rule.Error) in try Rule.Inventory.attempt(address) }
                return Self.state(answer: read.text, said: read.said)
            } catch {
                return .unread
            }
        }

        static func state(answer: Swift.String?, said: Swift.String) -> State {
            guard let answer else { return said.contains("returned error: 404") ? .closed : .unread }
            return Rule.Application.Sweep.Start.parsed(answer).flatMap { State(rawValue: Swift.String($0["state"])) } ?? .unread
        }
    }
#endif
