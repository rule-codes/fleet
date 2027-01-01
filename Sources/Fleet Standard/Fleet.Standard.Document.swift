#if Command
    package import Fleet

    extension Fleet.Standard {
        package enum Document: Hashable {
            case rfc(Swift.String)
            case html
            case unread(Swift.String)
        }
    }

    extension Fleet.Standard.Document {
        package init(of repository: Fleet.Repository.Slug) {
            if let number = Fleet.Standard.Text.match(repository.name[...], /ietf-rfc-([1-9]\d*)/)?.1 {
                self = .rfc(Swift.String(number))
            } else {
                self = repository.name == "whatwg-html" ? .html : .unread(repository.name)
            }
        }

        package var place: Swift.String? {
            switch self {
            case .rfc(let number): "https://www.rfc-editor.org/rfc/rfc\(number).txt"
            case .html: "https://raw.githubusercontent.com/whatwg/html/main/source"
            case .unread: nil
            }
        }

        package func contents(_ text: Swift.String, sentences: Swift.Bool = false) -> Fleet.Standard.Contents {
            switch self {
            case .rfc:
                let read = Fleet.Standard.Text(text)
                return .init(clauses: sentences ? read.clauses + read.sentences : read.clauses)

            case .html: return Fleet.Standard.Living(text).contents
            case .unread: return .init(clauses: [])
            }
        }
    }

    extension Fleet.Standard.Document: Swift.CustomStringConvertible {
        package var description: Swift.String {
            switch self {
            case .rfc(let number): "RFC \(number)"
            case .html: "WHATWG HTML"
            case .unread(let name): name
            }
        }
    }
#endif
