package import Fleet
import Git

extension Fleet.Instance {
    package static let tested = Self(
        organization: "rule-codes",
        interfaces: "rule-interfaces",
        forks: "rule-forks",
        products: "rule-works",
        others: ["rule-law"],
        accounts: ["coenttb"],
        author: .init(name: "Ada Tester", address: "ada@acme.example"),
        gitignores: [
            .init(owner: "rule-codes", name: "toolchain-issues"): "reproducers",
            .init(owner: "rule-law", name: "legal"): "legal",
            .init(owner: "rule-works", name: "rule-codes-rules"): "rule",
        ],
        prose: [.init(owner: "rule-codes", name: "toolchain-issues"), .init(owner: "coenttb", name: "swift-package-manager")]
    )
}
