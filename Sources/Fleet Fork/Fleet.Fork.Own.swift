#if Command
    import Git
    internal import Path
    package import JSON
    internal import Product_Macro
    package import Fleet
    internal import SwiftParser
    internal import SwiftSyntax

    extension Fleet.Fork {
        @Memberwise
        package struct Own: Swift.Sendable, Swift.Hashable {
            package var declarations: [Fleet.Fork.Own.Declaration]
        }
    }

    extension Fleet.Fork.Own {
        package init(files: [(path: Swift.String, text: Swift.String)]) {
            var declarations: [Fleet.Fork.Own.Declaration] = []
            for file in files.sorted(by: { $0.path < $1.path }) {
                guard let path = Path::Path(checking: file.path) else { continue }
                let tree = Parser.parse(source: file.text)
                var walker = Fleet.Fork.Own.Walker(
                    path: path,
                    converter: SourceLocationConverter(fileName: file.path, tree: tree)
                )
                walker.walk(tree.statements)
                declarations += walker.declarations
            }
            self.init(declarations: declarations)
        }

        package var lines: Swift.Int { declarations.reduce(0) { $0 &+ $1.lines } }

        package func measure(of subject: Swift.String) -> Swift.String {
            "rule codes lint: \(subject): measure: the fork's own code is \(declarations.count) "
                + "\(declarations.count == 1 ? "declaration" : "declarations") in \(lines) \(lines == 1 ? "line" : "lines") "
                + "that are not a typealias, a re-export or a one-call forwarder"
        }
    }

    extension Fleet.Fork.Own {
        package static func report(
            fork: Fleet.Fork.Own,
            upstream: Fleet.Fork.Own,
            of subject: Fleet.Fork.Oracle.Subject
        ) -> Swift.String {
            let lines = fork.declarations.map { "\(subject.repository): \($0.message)" }
            let count =
                "\(subject.repository)@\(subject.revision.description.prefix(12)): \(fork.declarations.count) declarations "
                + "of its own in \(fork.lines) lines; \(subject.upstream) \(subject.matches): "
                + "\(upstream.declarations.count) declarations in \(upstream.lines) lines"
            return (lines + [count]).joined(separator: "\n")
        }

        package static func json(
            fork: Fleet.Fork.Own,
            upstream: Fleet.Fork.Own,
            of subject: Fleet.Fork.Oracle.Subject
        ) -> JSON {
            .object([
                ("repository", .string(subject.repository.description)),
                ("revision", .string(subject.revision.description)),
                ("upstream", .string(subject.upstream)),
                ("matches", .string(subject.matches)),
                ("declarations", .number(fork.declarations.count)),
                ("lines", .number(fork.lines)),
                ("upstreamDeclarations", .number(upstream.declarations.count)),
                ("upstreamLines", .number(upstream.lines)),
                ("own", .array(fork.declarations.map(\.json))),
            ])
        }

        package static func line(unmeasured checkout: Swift.String, reason: Swift.String) -> Swift.String {
            "rule codes fork own: \(checkout): not measured: \(reason)"
        }
    }
#endif
