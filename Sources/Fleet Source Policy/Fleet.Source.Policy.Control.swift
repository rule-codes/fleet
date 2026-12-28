#if Command
    package import Git
    package import Fleet
    package import Source_Profile

    extension Fleet.Source.Policy {
        package struct Control: Hashable, Sendable {
            package let repository: Fleet::Fleet.Repository.Slug
            package let path: Git.Path
            package let rule: Fleet.Source.Check.ID
            package let findings: Swift.Int

            package init(
                repository: Fleet::Fleet.Repository.Slug,
                path: Git.Path,
                rule: Fleet.Source.Check.ID,
                findings: Swift.Int = 1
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
