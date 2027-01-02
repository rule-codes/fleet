#if Command
    package import Command
    import Environment
    package import Fleet

    extension Fleet.Application.Sweep {
        package struct Credential: Sendable, Command::Command.`Protocol` {
            package var action: Swift.String

            package init(action: Swift.String = "") {
                self.action = action
            }
        }
    }

    extension Fleet.Application.Sweep.Credential {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "credential",
                abstract: "A git credential helper that reads the private repositories of \(Fleet.organization) and \(Fleet.products) with their owner's read-only token.",
                discussion: """
                    git runs it with the action get, store or erase and gives it the request on standard input; it needs \
                    credential.useHttpPath to see the owner. For get on github.com, it answers a repository of \
                    \(Fleet.organization) with \(Self.secret(of: Fleet.organization)) and one of \(Fleet.products) with \(Self.secret(of: Fleet.products)). Another \
                    request, another action or an empty variable answers nothing, so git goes on as without a helper. \
                    The token is never printed to the log: git reads it from this helper's output.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Positional<Self, Swift.String>(
                    \.action,
                    name: "action",
                    placeholder: "action",
                    help: .init(abstract: "What git asks: get, store or erase.")
                )
            }
        }

        package static var variables: [Swift.String: Swift.String] {
            Fleet.Instance.stated([Fleet.organization, Fleet.products]).reduce(into: [:]) { $0[$1] = Self.secret(of: $1) }
        }

        private static func secret(of organization: Swift.String) -> Swift.String {
            "MACOS_READ_" + Swift.String(organization.uppercased().map { $0 == "-" ? "_" : $0 })
        }

        package static func variable(action: Swift.String, request: [Swift.String]) -> Swift.String? {
            guard action == "get" else { return nil }
            var host = ""
            var path = ""
            for line in request {
                if line.hasPrefix("host=") { host = Swift.String(line.dropFirst(5)) }
                if line.hasPrefix("path=") { path = Swift.String(line.dropFirst(5)) }
            }
            guard host == "github.com" else { return nil }
            return variables[Swift.String(path.prefix { $0 != "/" })]
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            var request: [Swift.String] = []
            while let line = Swift.readLine(), !line.isEmpty { request.append(line) }
            guard let variable = Self.variable(action: action, request: request),
                let token = Environment.read(variable), !token.isEmpty
            else { return }
            print("username=x-access-token\npassword=\(token)")
        }
    }
#endif
