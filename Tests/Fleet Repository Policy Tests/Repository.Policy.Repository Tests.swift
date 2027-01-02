#if Command
    import Fleet
    import Foundation
    import Fleet_Test_Support
    import Testing

    @testable import Fleet_Repository_Policy

    extension Fleet.Repository.Policy.Repository {
        @Suite(.instance)
        struct Test {
            typealias Policy = Fleet.Repository.Policy

            static func repository(
                _ name: Swift.String = "rule-codes/core",
                visibility: Swift.String = "public",
                archived: Swift.Bool = false,
                disabled: Swift.Bool = false,
                fork: Swift.Bool = false,
                size: Swift.Int = 1
            ) -> Policy.Repository {
                .init(id: 1, name: "core", fullName: name, visibility: visibility, archived: archived, disabled: disabled, fork: fork, size: size)
            }

            static let excluded: [(Policy.Repository, Policy.Exclusion)] = [
                (repository("tenthijeboonkkamp/core"), .deniedOwner), (repository(visibility: "private"), .notPublic), (repository(archived: true), .archived),
                (repository(disabled: true), .disabled), (repository(fork: true), .fork), (repository(size: 0), .empty),
            ]

            @Test(arguments: excluded)
            func `a repository that reports no vulnerabilities is excluded, with why`(repository: Policy.Repository, reason: Policy.Exclusion) {
                #expect(Policy.decision(for: repository, manifestKind: "file", vulnerabilityReporting: .disabled) == .excluded(reason))
            }

            @Test
            func `a package is asked to report where it does not yet`() {
                func decision(_ kind: Swift.String?, _ reporting: Policy.Reporting?) -> Policy.Decision {
                    Policy.decision(for: Self.repository(), manifestKind: kind, vulnerabilityReporting: reporting)
                }
                #expect(decision("file", .disabled) == .enable)
                #expect(decision("file", .enabled) == .converged)
                #expect(decision("file", nil) == .excluded(.missingRootManifest))
                #expect(decision(nil, .enabled) == .excluded(.missingRootManifest))
                #expect(decision("symlink", .enabled) == .excluded(.rootManifestNotFile))
            }

            @Test
            func `a repository reads GitHub's names`() throws {
                let json = """
                    {"id": 1, "name": "core", "full_name": "rule-codes/core", "visibility": "public", "archived": false, "disabled": false, "fork": false, "size": 1}
                    """
                #expect(try JSONDecoder().decode(Policy.Repository.self, from: Data(json.utf8)) == Self.repository())
            }
        }
    }
#endif
