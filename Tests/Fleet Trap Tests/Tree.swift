#if Command
    import Fleet

    @testable import Fleet_Trap

    enum Tree {
        typealias Node = Fleet.Trap.Node

        static let int = "$sSiD"
        static let array = "$sSaySiGD"

        static func node(_ kind: Swift.String, _ type: Swift.String = "", texts: [Swift.String: Swift.String] = [:], _ parts: [(key: Swift.String, node: Node)] = []) -> Node {
            let range = Node(kind: "range")
            range.numbers = ["start": 0, "end": 1]
            let node = Node(kind: kind)
            node.texts = texts
            node.texts["type"] = type
            node.parts = parts + [("range", range)]
            return node
        }

        static func node(_ kind: Swift.String, _ parts: [(key: Swift.String, node: Node)]) -> Node { node(kind, "", parts) }

        private static func declaration(_ name: Swift.String, _ usr: Swift.String) -> (key: Swift.String, node: Node) {
            let node = Node(kind: "decl_ref")
            node.texts = ["base_name": name, "decl_usr": usr]
            return ("decl", node)
        }

        static func name(_ name: Swift.String, _ type: Swift.String = int, usr: Swift.String = "") -> Node {
            node("declref_expr", type, [declaration(name, usr)])
        }

        static func member(_ name: Swift.String, of base: Node, _ type: Swift.String = int, usr: Swift.String = "s:Sa5countSivp") -> Node {
            node("member_ref_expr", type, [declaration(name, usr), ("base", base)])
        }

        static func number(_ value: Swift.Int) -> Node {
            let node = node("integer_literal_expr", int, texts: ["value": "\(value.magnitude)"])
            if value < 0 { node.flags.insert("negative") }
            return node
        }

        static func list(_ arguments: [(label: Swift.String, node: Node)]) -> (key: Swift.String, node: Node) {
            ("args", node("argument_list", arguments.map { ("args", node("argument", texts: ["label": $0.label], [("expr", $0.node)])) }))
        }

        static func call(
            _ name: Swift.String,
            _ type: Swift.String = int,
            usr: Swift.String = "s:s",
            on receiver: Node? = nil,
            _ arguments: [(label: Swift.String, node: Node)] = []
        ) -> Node {
            var function = Self.name(name, "", usr: usr)
            if let receiver { function = node("dot_syntax_call_expr", [("fn", function), list([("", receiver)])]) }
            return node("call_expr", type, [("fn", function), list(arguments)])
        }

        static func pair(_ left: Node, _ sign: Swift.String, _ right: Node, _ type: Swift.String = int) -> Node {
            node("binary_expr", type, [("fn", name(sign, "", usr: "s:s")), list([("", left), ("", right)])])
        }

        static func element(_ base: Node, _ place: Node, usr: Swift.String = "s:Sayxs", _ type: Swift.String = int) -> Node {
            node("subscript_expr", type, [declaration("subscript", usr), ("base", base), list([("", place)])])
        }

        static func named(_ name: Swift.String) -> Node {
            let base = Node(kind: "base_name")
            base.texts["name"] = name
            let whole = Node(kind: "decl_name")
            whole.parts = [("base_name", base)]
            return node("pattern_named", [("name", whole)])
        }
    }
#endif
