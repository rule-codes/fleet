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
            text.matches(of: /github\.com\/(?<owner>[A-Za-z0-9_.\-]+)\/(?<name>[A-Za-z0-9_.\-]+)\/issues\/(?<number>[0-9]+)/).map {
                Self(repository: "\($0.owner)/\($0.name)", number: Swift.String($0.number))
            }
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
