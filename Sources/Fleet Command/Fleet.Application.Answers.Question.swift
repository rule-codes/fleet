#if Command
    import Command
    import Console
    import JSON
    import Process
    import Fleet
    import Fleet_Readme
    import Time

    extension Fleet.Application.Answers {

        enum Question: Swift.String, Sendable, CaseIterable {
            case guidance
            case placement
            case roles
            case checks
            case readiness
            case traits
            case interface
        }
    }

    extension Fleet.Application.Answers.Question {
        func path(of repository: Swift.String) -> Swift.String {
            switch self {
            case .guidance: "/guidance.json?repository=\(repository)&kind=source"
            case .placement: "/repositories/placement.json"
            case .roles: "/repositories/roles.json"
            case .checks: "/repositories/checks.json"
            case .readiness: "/repositories/ready.json"
            case .traits: "/repositories/traits.json?repository=\(repository)"
            case .interface: "/packages/\(repository)/interface.json"
            }
        }

        func read(_ text: Swift.String, repository: Swift.String) throws(Fleet::Fleet.Error) {
            switch self {
            case .guidance:
                guard let slug = Fleet::Fleet.Repository.Slug(repository) else { throw .configuration("\(repository) is no owner/name") }
                _ = try Fleet.Application.Context.markdown(text, repository: slug)

            case .placement:
                guard try Fleet::Fleet.Inventory(Swift.Array(text.utf8))[repository] != nil else { throw .configuration("it does not hold \(repository)") }

            case .roles:
                guard try Fleet::Fleet.Roles(Swift.Array(text.utf8)) != Fleet::Fleet.Roles() else { throw .configuration("it holds no role") }

            case .checks:
                guard try !Fleet.Application.Tag.Swept(text).built.isEmpty else { throw .configuration("it holds no check of a build") }

            case .readiness:
                guard try !Fleet.Application.Tag.Readiness(text).missing.isEmpty else { throw .configuration("it holds no repository") }

            case .traits:
                _ = try Fleet.Application.Traits.derivation(text, package: repository)

            case .interface:
                guard try !Fleet::Fleet.Readme.Interface(json: text).modules.isEmpty else { throw .configuration("it holds no symbol") }
            }
        }
    }
#endif
