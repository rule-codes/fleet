#if Command
    package import Command
    import Console
    import Process
    import Process_Current
    package import Fleet
    import Fleet_Composition
    import Fleet_Policy
    import Fleet_Sweep

    extension Fleet.Application.Sweep {
        package struct LintID: Sendable, Command::Command.`Protocol` {
            package var tree: Swift.String

            package init(tree: Swift.String = "") {
                self.tree = tree
            }
        }
    }

    extension Fleet.Application.Sweep.LintID {
        package static var configuration: Command::Command.Configuration {
            .init(
                name: "lint-id",
                abstract: "Print the id of rule's lint rules at a commit of rule.",
                discussion: """
                    The id is a hash over the files that decide a finding: the lint rules, the source tools with their \
                    settings and versions, the manifest, and the revisions this rule was built with of the packages that hold \
                    rules. Two commits of rule that lint alike print the same id. The \
                    <tree> file is the output of `git ls-tree -r <commit>` in a checkout of rule. The exit status is 0 \
                    when the id is printed, 2 when the file could not be read.
                    """
            )
        }

        package static var schema: Command::Command.Schema.Definition<Self> {
            .init {
                Command::Command.Option(
                    \.tree,
                    name: .long(.literal("tree")),
                    placeholder: "file",
                    help: .init(abstract: "The output of git ls-tree -r for a commit of rule.")
                )
            }
        }

        package mutating func run() async throws(Fleet::Fleet.Error) {
            do throws(Fleet::Fleet.Error) {
                let listing = try Fleet::Fleet.Composition.text(at: try Fleet.Application.Compose.path(tree))
                print(Fleet::Fleet.Sweep.Lint.Identity.id(listing: listing, revisions: Fleet.Application.Version.revisions, rules: Fleet::Fleet.Policy.current.rules))
            } catch {
                Console.Output.error("rule codes sweep lint-id: \(error)\n")
                Process.Exit.normal(2)
            }
        }
    }
#endif
