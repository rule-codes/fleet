#if Command
    package import Version

    extension Version.Semantic {
        package init?(release text: Swift.String) {
            let parts = text.split(separator: ".", omittingEmptySubsequences: false)
            let isShort = parts.count < 3 && parts.allSatisfy { !$0.isEmpty && $0.allSatisfy(\.isNumber) }
            self.init(parsing: isShort ? (parts + ["0", "0"]).prefix(3).joined(separator: ".") : text)
        }
    }
#endif
