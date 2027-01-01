#if Command
    import Environment
    import JSON
    import Fleet
    import Fleet_Reason

    extension Fleet.Application.Reasons {
        static let site = "https://rule.codes"

        static let location = "\(site)/hooks/census/reasons/statements"

        static func asked(_ repositories: [Fleet::Fleet.Repository.Slug], waits: [Swift.UInt8]) async throws(Fleet::Fleet.Error) -> Swift.String {
            try await asked(repositories, bearer: nil, waits: waits)
        }

        static func asked(
            _ repositories: [Fleet::Fleet.Repository.Slug],
            bearer: Swift.String?,
            waits: [Swift.UInt8] = Fleet.Inventory.waits
        ) async throws(Fleet::Fleet.Error) -> Swift.String {
            let question = JSON.object([("repositories", .array(repositories.map { .string($0.description) }))]).serialize()
            let options = [("max-time", "300"), ("header", "Content-Type: application/json")] + signed(by: bearer) + [("data", question)]
            return try await sent(options, to: location, as: "the written reasons", waits: waits)
        }

        static func bearer(
            reading variable: (Swift.String) -> Swift.String? = { Environment.read($0) },
            waits: [Swift.UInt8] = Fleet.Inventory.waits
        ) async throws(Fleet::Fleet.Error) -> Swift.String? {
            guard let address = variable("ACTIONS_ID_TOKEN_REQUEST_URL"), let token = variable("ACTIONS_ID_TOKEN_REQUEST_TOKEN"), !address.isEmpty, !token.isEmpty else { return nil }
            let text = try await sent(signed(by: token), to: "\(address)&audience=\(site)", as: "the identity token of the run", waits: waits)
            guard let value = Swift.String(try Fleet::Fleet.Reason.json(parsing: text)["value"] as JSON?), !value.isEmpty else {
                throw .unmeasured("GitHub's answer holds no identity token of the run")
            }
            return value
        }

        private static func signed(by token: Swift.String?) -> [(Swift.String, Swift.String)] {
            token.map { [("header", "Authorization: Bearer \($0)")] } ?? []
        }

        private static func sent(
            _ options: [(Swift.String, Swift.String)],
            to address: Swift.String,
            as subject: Swift.String,
            waits: [Swift.UInt8]
        ) async throws(Fleet::Fleet.Error) -> Swift.String {
            let written = options.map { "\($0) = \(Fleet.Application.Sweep.Heads.quoted($1))\n" }.joined()
            return try await Fleet.Inventory.retrying(subject, from: address, option: "--reasons", waits: waits) { () async throws(Fleet::Fleet.Error) in
                try await Fleet.Application.Compose.blocking { () throws(Fleet::Fleet.Error) in try Fleet.Inventory.attempt(address, options: written) }
            }
        }
    }
#endif
