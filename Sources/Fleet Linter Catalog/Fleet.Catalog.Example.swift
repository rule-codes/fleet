#if Command
    package import Lint
    package import Lint_Place
    package import Fleet

    extension Fleet.Catalog {
        package struct Example: Sendable, Equatable {
            package let path: Path::Path
            package let source: Swift::String
            package let files: [Swift::String: Swift::String]
            package let facts: [Swift::String]

            package init(
                path: Path::Path,
                source: Swift::String,
                files: [Swift::String: Swift::String] = [:],
                facts: [Swift::String] = []
            ) {
                self.path = path
                self.source = source
                self.files = files
                self.facts = facts
            }
        }
    }

    extension Fleet.Catalog.Example {
        package init(_ control: Lint.Rule.Control) {
            var facts: [Swift::String] = []
            switch control.license {
            case .unread: break
            case .absent: facts.append("no LICENSE file")

            case .text(let text):
                let first = text.split(separator: "\n", omittingEmptySubsequences: true).first.map { Swift::String($0) }
                facts.append("a LICENSE file that begins: \(first?.drop { $0.isWhitespace } ?? "")")
            }
            if let repository = control.repository { facts.append("the repository \(repository.name), a \(repository.kind)") }
            facts += control.documents.sorted().map { "the document \($0)" }
            facts += control.packages.sorted().map { "the nested package \($0)" }
            let files = control.files.reduce(into: [:]) { files, file in files[file.key.portable] = file.value }
            self.init(path: control.path, source: control.source, files: files, facts: facts)
        }

        package var kind: Fleet.Source.Kind { Fleet.Catalog.kind(of: path) }
    }
#endif
