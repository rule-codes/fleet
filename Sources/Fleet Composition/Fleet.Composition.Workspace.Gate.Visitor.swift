#if Command
    internal import Fleet
    internal import SwiftSyntax

    extension Fleet.Composition.Workspace.Gate {
        final class Visitor: SyntaxVisitor {
            let gate: Fleet.Composition.Workspace.Gate
            var isHidden = false
            var shut = 0
            var open = 0

            init(gate: Fleet.Composition.Workspace.Gate) {
                self.gate = gate
                super.init(viewMode: .sourceAccurate)
            }

            override func visit(_ node: IfConfigDeclSyntax) -> SyntaxVisitorContinueKind {
                var isDecided = false
                for clause in node.clauses {
                    let value = clause.condition.map { gate.holds($0) } ?? true
                    let isShut = isDecided || value == false
                    let outer = isHidden
                    isHidden = outer || isShut
                    if let elements = clause.elements { walk(elements) }
                    isHidden = outer
                    isDecided = isDecided || value == true
                }
                return .skipChildren
            }

            override func visit(_ node: FunctionDeclSyntax) -> SyntaxVisitorContinueKind {
                let isMarked = node.attributes.contains { $0.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "Test" }
                if isMarked || node.name.text.starts(with: #/test[A-Z_]/#) {
                    if isHidden { shut += 1 } else { open += 1 }
                }
                return .visitChildren
            }
        }
    }
#endif
