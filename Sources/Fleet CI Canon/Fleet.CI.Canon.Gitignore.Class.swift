#if Command
    internal import Git
    package import Fleet

    extension Fleet.CI.Canon.Gitignore {
        package enum Class: String, CaseIterable, Sendable, Equatable {
            case package

            case scaffold

            case rule

            case product

            case generator

            case interface

            case fork

            case profile

            case legal

            case reproducers

            case tap

            case dotfiles

            case skills
        }
    }

    extension Fleet.CI.Canon.Gitignore.Class {
        internal var canonPath: Git.Path { "canon/gitignore-\(rawValue).txt" }

        package static let assignments: [Fleet::Fleet.Repository.Slug: Self] = [
            .init(owner: "rule-law", name: "legal"): .legal,
            .init(owner: Fleet::Fleet.organization, name: "toolchain-issues"): .reproducers,
        ]

        package static func of(repository: Fleet::Fleet.Repository.Slug, manifest: String?) -> Fleet.CI.Canon.Gitignore.Class {
            if let assigned = assignments[repository] { return assigned }
            if repository.description == "\(Fleet::Fleet.products)/rule-codes-rules" { return .rule }
            if repository.owner.description == Fleet::Fleet.forks { return .fork }
            if repository.description.hasSuffix("/.github") { return .profile }
            guard let manifest else { return conventional(repository) ?? .scaffold }
            if repository.owner.description == Fleet::Fleet.interfaces { return .interface }
            if manifest.contains("Generation\"") || manifest.contains("Generator\"") {
                return .generator
            }
            return .package
        }

        private static func conventional(_ repository: Fleet::Fleet.Repository.Slug) -> Fleet.CI.Canon.Gitignore.Class? {
            let name = repository.description
            if name.hasSuffix("/dotfiles") { return .dotfiles }
            if name.hasSuffix("/skills") || name.hasSuffix("/Skills") { return .skills }
            if name.contains("/homebrew-") { return .tap }
            return nil
        }
    }
#endif
