#if Command
    package import Git
    package import Lint_Place

    extension Fleet.Source.Repair {
        package struct Operation: Hashable, Sendable {
            package let edit: Lint.Rule.Repair.Edit<Git.Path, [UInt8]>
            package let expected: Swift.String?

            private init(edit: Lint.Rule.Repair.Edit<Git.Path, [UInt8]>, expected: Swift.String?) {
                self.edit = edit
                self.expected = expected
            }
        }
    }

    extension Fleet.Source.Repair.Operation {
        package static func rewrite(path: Git.Path, expected: Swift.String, replacement: [UInt8]) -> Self {
            .init(edit: .rewrite(path: path, contents: replacement), expected: expected)
        }

        package static func create(path: Git.Path, contents: [UInt8]) -> Self {
            .init(edit: .create(path: path, contents: contents), expected: nil)
        }

        package static func move(from: Git.Path, to: Git.Path, expected: Swift.String) -> Self {
            .init(edit: .move(from: from, to: to), expected: expected)
        }

        package static func delete(path: Git.Path, expected: Swift.String) -> Self {
            .init(edit: .delete(path: path), expected: expected)
        }
    }
#endif
