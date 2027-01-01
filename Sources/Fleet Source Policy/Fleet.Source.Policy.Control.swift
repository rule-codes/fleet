#if Command
    package import Cardinal
    package import Git
    package import Fleet
    package import Lint_Check

    extension Fleet.Source.Policy {
        package struct Control: Hashable, Sendable {
            package let repository: Fleet::Fleet.Repository.Slug
            package let path: Git.Path
            package let rule: Lint_Place::Lint.Check.Rule.ID
            package let findings: Cardinal

            package init(
                repository: Fleet::Fleet.Repository.Slug,
                path: Git.Path,
                rule: Lint_Place::Lint.Check.Rule.ID,
                findings: Cardinal = 1
            ) {
                self.repository = repository
                self.path = path
                self.rule = rule
                self.findings = findings
            }
        }

        package func controls(
            negativeFor repository: Fleet::Fleet.Repository.Slug
        ) -> [Git.Path: Control] {
            var controls: [Git.Path: Control] = [:]
            for control in negativeControls where control.repository == repository {
                controls[control.path] = control
            }
            return controls
        }
    }

    extension Fleet.Source.Policy.Control {

        package var identity: Swift.String { "\(repository):\(path)" }
    }
#endif
